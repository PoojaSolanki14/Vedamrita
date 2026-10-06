import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vedamrita/core/constants/app_constants.dart';
import 'package:vedamrita/core/constants/firestore_paths.dart';
import 'package:vedamrita/core/theme/app_typography.dart';
import 'package:vedamrita/shared/models/app_settings.dart';
import 'package:vedamrita/shared/models/daily_activity.dart';
import 'package:vedamrita/shared/models/sync_state.dart';
import 'package:vedamrita/shared/repositories/account_repository.dart';
import 'package:vedamrita/shared/repositories/scripture_repository.dart';

/// Cloud sync, in the parts that can be wrong without anything throwing.
///
/// Sync failures are not crashes. They are a number that is quietly too low, a
/// preference that silently followed the wrong device, or a reassuring label
/// over an empty queue. Every test here targets one of those.
///
/// The merge rules are pure functions precisely so they can be tested without a
/// Firestore project — the network plumbing around them is thin and boring; the
/// arithmetic is where the data gets lost.
void main() {
  group('activity merges across devices', () {
    DailyActivity own(int seconds, {int opens = 0}) =>
        DailyActivity(date: DateTime(2026, 3, 12), seconds: seconds, opens: opens);

    Map<String, dynamic> device(int seconds, {int opens = 0, int completions = 0}) =>
        <String, dynamic>{'seconds': seconds, 'opens': opens, 'completions': completions};

    test('two devices on the same day add up', () {
      // The whole reason this is not last-write-wins. Twelve minutes on a phone
      // and five on a tablet is seventeen, and both "12" and "5" are wrong.
      final DailyActivity total = DailyActivity.sumAcrossDevices(
        own: own(720, opens: 3),
        others: <Object?>[device(300, opens: 2)],
      );

      expect(total.seconds, 1020);
      expect(total.opens, 5);
    });

    test('merging is idempotent', () {
      // A sync that lands twice must not count the same minutes twice. This is
      // what a running total could never survive, and why each device owns a
      // slot rather than incrementing a shared number.
      final List<Object?> others = <Object?>[device(300)];

      final DailyActivity once =
          DailyActivity.sumAcrossDevices(own: own(720), others: others);
      final DailyActivity twice =
          DailyActivity.sumAcrossDevices(own: own(720), others: others);

      expect(once.seconds, twice.seconds);
      expect(twice.seconds, 1020);
    });

    test('a day this device never read still counts the others', () {
      final DailyActivity total = DailyActivity.sumAcrossDevices(
        own: own(0),
        others: <Object?>[device(600, opens: 4)],
      );

      expect(total.seconds, 600);
      expect(total.isEmpty, isFalse);
    });

    test('three devices all contribute', () {
      final DailyActivity total = DailyActivity.sumAcrossDevices(
        own: own(100),
        others: <Object?>[device(200), device(300)],
      );
      expect(total.seconds, 600);
    });

    test('a malformed device entry is skipped, not fatal', () {
      final DailyActivity total = DailyActivity.sumAcrossDevices(
        own: own(100),
        others: <Object?>['not a map', null, device(50)],
      );
      expect(total.seconds, 150);
    });
  });

  group('scripture progress merges by union', () {
    Map<String, dynamic> progress({
      required List<String> verses,
      int? chapter,
      String? lastVerse,
      String? at,
    }) =>
        <String, dynamic>{
          'verseIds': verses,
          'lastChapter': chapter,
          'lastVerseId': lastVerse,
          'updatedAt': ?at,
        };

    test('verses read on either device survive', () {
      final Map<String, dynamic> merged = ScriptureRepository.mergeProgress(
        local: progress(verses: <String>['bhagavad_gita_1_1', 'bhagavad_gita_1_2']),
        remote: progress(verses: <String>['bhagavad_gita_1_2', 'bhagavad_gita_1_9']),
      );

      expect(
        (merged['verseIds'] as List<dynamic>).toSet(),
        <String>{'bhagavad_gita_1_1', 'bhagavad_gita_1_2', 'bhagavad_gita_1_9'},
      );
    });

    test('the union never shrinks, even against an empty remote', () {
      // The failure this guards: a device that has never synced pulls an empty
      // document and adopts it, wiping progress that was only ever local.
      final Map<String, dynamic> merged = ScriptureRepository.mergeProgress(
        local: progress(verses: <String>['isha_upanishad_1_4']),
        remote: progress(verses: <String>[]),
      );

      expect(merged['verseIds'], contains('isha_upanishad_1_4'));
    });

    test('duplicates collapse', () {
      final Map<String, dynamic> merged = ScriptureRepository.mergeProgress(
        local: progress(verses: <String>['a', 'a', 'b']),
        remote: progress(verses: <String>['b', 'c']),
      );
      expect((merged['verseIds'] as List<dynamic>).length, 3);
    });

    test('the more recent reading position wins', () {
      final Map<String, dynamic> merged = ScriptureRepository.mergeProgress(
        local: progress(
          verses: <String>['bhagavad_gita_1_5'],
          chapter: 1,
          lastVerse: 'bhagavad_gita_1_5',
          at: '2026-03-10T10:00:00.000',
        ),
        remote: progress(
          verses: <String>['bhagavad_gita_1_9'],
          chapter: 1,
          lastVerse: 'bhagavad_gita_1_9',
          at: '2026-03-12T10:00:00.000',
        ),
      );

      expect(merged['lastVerseId'], 'bhagavad_gita_1_9');
    });

    test('an older remote position does not overwrite a newer local one', () {
      final Map<String, dynamic> merged = ScriptureRepository.mergeProgress(
        local: progress(
          verses: <String>['bhagavad_gita_1_9'],
          lastVerse: 'bhagavad_gita_1_9',
          at: '2026-03-12T10:00:00.000',
        ),
        remote: progress(
          verses: <String>['bhagavad_gita_1_5'],
          lastVerse: 'bhagavad_gita_1_5',
          at: '2026-03-10T10:00:00.000',
        ),
      );

      expect(merged['lastVerseId'], 'bhagavad_gita_1_9');
      // ...and the older device's verse is still adopted.
      expect(merged['verseIds'], contains('bhagavad_gita_1_5'));
    });

    test('a first sync with no local record takes the remote position', () {
      final Map<String, dynamic> merged = ScriptureRepository.mergeProgress(
        local: null,
        remote: progress(
          verses: <String>['bhagavad_gita_1_1'],
          chapter: 1,
          lastVerse: 'bhagavad_gita_1_1',
          at: '2026-03-12T10:00:00.000',
        ),
      );

      expect(merged['lastVerseId'], 'bhagavad_gita_1_1');
      expect(merged['pendingSync'], isFalse);
    });

    test('a merged record is not left flagged for push', () {
      // It was just reconciled with the server, so re-pushing it would be a
      // write that changes nothing and a pending count that never reaches zero.
      final Map<String, dynamic> merged = ScriptureRepository.mergeProgress(
        local: progress(verses: <String>['a']),
        remote: progress(verses: <String>['b']),
      );
      expect(merged['pendingSync'], isFalse);
    });
  });

  group('the device/account split', () {
    const AppSettings base = AppSettings();

    test('changing the theme does not touch the account fingerprint', () {
      // settings_repository.dart's original reasoning, enforced: theme and font
      // size are properties of this screen in this room. A phone at night and a
      // tablet at a desk are allowed to disagree.
      expect(
        base.copyWith(themeMode: ThemeMode.dark).accountFingerprint,
        base.accountFingerprint,
      );
    });

    test('changing the font scale does not touch it either', () {
      expect(
        base.copyWith(fontScale: AppFontScale.large).accountFingerprint,
        base.accountFingerprint,
      );
    });

    test('changing the meaning language does', () {
      expect(
        base.copyWith(preferredLanguage: AppLanguage.gujarati).accountFingerprint,
        isNot(base.accountFingerprint),
      );
    });

    test('changing the favourite deity does', () {
      expect(
        base.copyWith(favouriteDeityId: 'shiva').accountFingerprint,
        isNot(base.accountFingerprint),
      );
    });

    test('reordering the home screen does', () {
      expect(
        base.copyWith(
          homeSectionOrder: <HomeSection>[HomeSection.values.last, HomeSection.values.first],
        ).accountFingerprint,
        isNot(base.accountFingerprint),
      );
    });

    test('hidden sections compare as a set, not a list order', () {
      // Otherwise the same configuration reached in a different order reads as
      // an edit, and two devices push each other back and forth forever.
      final Set<HomeSection> forwards = <HomeSection>{
        HomeSection.values.first,
        HomeSection.values.last,
      };
      final Set<HomeSection> backwards = <HomeSection>{
        HomeSection.values.last,
        HomeSection.values.first,
      };

      expect(
        base.copyWith(hiddenHomeSections: forwards).accountFingerprint,
        base.copyWith(hiddenHomeSections: backwards).accountFingerprint,
      );
    });

    test('no key is on both the account and device-only lists', () {
      final Set<String> account = AccountRepository.accountKeys.toSet();
      final Set<String> device = AccountRepository.deviceOnlyKeys.toSet();
      expect(account.intersection(device), isEmpty);
    });

    test('device-only preferences are never uploaded', () {
      // The list that actually governs what leaves the device is the account
      // allowlist. This asserts the things that must not be on it are not.
      for (final String key in <String>[
        PrefKeys.themeMode,
        PrefKeys.fontScale,
        'show_transliteration',
        'keep_screen_awake',
        PrefKeys.deviceId,
        // Read-aloud pace and voice. The voice especially: a voice name
        // identifies a pack installed on *this* handset, so syncing it to a
        // device without that pack selects nothing at all.
        'speech_rate',
        'speech_voice',
      ]) {
        expect(
          AccountRepository.accountKeys,
          isNot(contains(key)),
          reason: '$key would follow the account to another device',
        );
      }
    });

    test('the preferences that make a new device feel like yours are uploaded', () {
      for (final String key in <String>[
        PrefKeys.preferredLanguage,
        'favourite_deity',
        'home_section_order',
        'reminder_settings',
      ]) {
        expect(AccountRepository.accountKeys, contains(key));
      }
    });
  });

  group('sync state', () {
    test('an empty queue before the first sync is not "backed up"', () {
      // The bug this replaces: the profile screen said "Synced — your data is
      // backed up" to anyone signed in, including a device that had never once
      // reached the server. Nothing pending is not the same as everything sent.
      const SyncState never = SyncState(pendingCount: 0);
      expect(never.isFullySynced, isFalse);
    });

    test('a completed sync with an empty queue is', () {
      final SyncState done = SyncState(lastSyncedAt: DateTime(2026, 3, 12));
      expect(done.isFullySynced, isTrue);
    });

    test('a completed sync with work still queued is not', () {
      final SyncState partial =
          SyncState(lastSyncedAt: DateTime(2026, 3, 12), pendingCount: 3);
      expect(partial.isFullySynced, isFalse);
      expect(partial.hasPending, isTrue);
    });

    test('being signed out is not a problem to report', () {
      // Guest mode is the app working as designed, and telling someone who
      // never signed in that their sync failed would be both wrong and alarming.
      expect(SyncStatus.unavailable.isProblem, isFalse);
      expect(SyncStatus.offline.isProblem, isFalse);
      expect(SyncStatus.failed.isProblem, isTrue);
    });

    test('only a run the user asked for reports its failure', () {
      expect(SyncTrigger.manual.isUserInitiated, isTrue);
      for (final SyncTrigger background in <SyncTrigger>[
        SyncTrigger.signIn,
        SyncTrigger.connectivityRestored,
        SyncTrigger.appResume,
      ]) {
        expect(background.isUserInitiated, isFalse);
      }
    });

    test('clearing a failure does not discard the last successful sync time', () {
      final SyncState failed = SyncState(
        status: SyncStatus.failed,
        lastSyncedAt: DateTime(2026, 3, 12),
        failureMessage: 'Could not sync favourites',
      );

      final SyncState retrying =
          failed.copyWith(status: SyncStatus.syncing, clearFailure: true);

      expect(retrying.failureMessage, isNull);
      expect(retrying.lastSyncedAt, DateTime(2026, 3, 12));
    });
  });
}
