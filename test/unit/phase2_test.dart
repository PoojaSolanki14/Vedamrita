import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vedamrita/core/services/audio_service.dart';
import 'package:vedamrita/shared/models/download_model.dart';
import 'package:vedamrita/shared/models/reminder_settings.dart';

/// Tests for Phase 2's pure logic.
///
/// The audio and download features cannot be exercised end-to-end without
/// recordings, so these cover the parts that can be wrong *before* any audio
/// exists: state maths, repeat cycling, byte formatting and reminder
/// serialisation.
void main() {
  group('AudioPlayerState.progress', () {
    test('is zero when the duration is unknown', () {
      // The guard that stops a NaN reaching the progress bar and throwing.
      const AudioPlayerState state = AudioPlayerState(
        position: Duration(seconds: 5),
      );
      expect(state.progress, 0);
    });

    test('is the position/duration ratio', () {
      const AudioPlayerState state = AudioPlayerState(
        position: Duration(seconds: 30),
        duration: Duration(minutes: 2),
      );
      expect(state.progress, closeTo(0.25, 0.0001));
    });

    test('clamps when the position overruns the duration', () {
      const AudioPlayerState state = AudioPlayerState(
        position: Duration(seconds: 200),
        duration: Duration(seconds: 100),
      );
      expect(state.progress, 1.0);
    });
  });

  group('AudioPlayerState queue flags', () {
    test('a single track has no queue and no next/previous', () {
      const AudioPlayerState state = AudioPlayerState(
        contentId: 'a',
        queueLength: 1,
      );
      expect(state.hasQueue, isFalse);
      expect(state.hasNext, isFalse);
      expect(state.hasPrevious, isFalse);
    });

    test('mid-queue has both directions', () {
      const AudioPlayerState state = AudioPlayerState(
        contentId: 'b',
        queueLength: 5,
        queueIndex: 2,
      );
      expect(state.hasQueue, isTrue);
      expect(state.hasNext, isTrue);
      expect(state.hasPrevious, isTrue);
    });

    test('the last item has no next', () {
      const AudioPlayerState state = AudioPlayerState(
        contentId: 'c',
        queueLength: 3,
        queueIndex: 2,
      );
      expect(state.hasNext, isFalse);
      expect(state.hasPrevious, isTrue);
    });
  });

  group('AudioPlayerState.copyWith', () {
    test('clearTrack resets the queue as well as the track', () {
      const AudioPlayerState state = AudioPlayerState(
        contentId: 'a',
        title: 'Title',
        queueLength: 4,
        queueIndex: 2,
      );
      final AudioPlayerState cleared = state.copyWith(clearTrack: true);

      expect(cleared.contentId, isNull);
      expect(cleared.title, '');
      expect(cleared.queueLength, 0);
      expect(cleared.queueIndex, 0);
    });

    test('clearSleepTimer removes the deadline', () {
      final AudioPlayerState state = const AudioPlayerState()
          .copyWith(sleepTimerEnds: DateTime(2026, 5, 5, 22));
      expect(state.sleepTimerActive, isTrue);
      expect(state.copyWith(clearSleepTimer: true).sleepTimerActive, isFalse);
    });
  });

  group('sleep timer remaining', () {
    test('is floored at zero once the deadline passes', () {
      final AudioPlayerState state = const AudioPlayerState()
          .copyWith(sleepTimerEnds: DateTime.now().subtract(const Duration(minutes: 5)));
      expect(state.sleepTimerRemaining, Duration.zero);
    });
  });

  group('AudioRepeatMode', () {
    test('cycles off -> one -> all -> off', () {
      expect(AudioRepeatMode.off.next, AudioRepeatMode.one);
      expect(AudioRepeatMode.one.next, AudioRepeatMode.all);
      expect(AudioRepeatMode.all.next, AudioRepeatMode.off);
    });

    test('returns to the start after three steps', () {
      AudioRepeatMode mode = AudioRepeatMode.off;
      for (int i = 0; i < 3; i++) {
        mode = mode.next;
      }
      expect(mode, AudioRepeatMode.off);
    });
  });

  group('formatBytes', () {
    test('renders each magnitude', () {
      expect(formatBytes(0), '0 KB');
      expect(formatBytes(512), '512 B');
      expect(formatBytes(2048), '2 KB');
      expect(formatBytes(5 * 1024 * 1024), '5.0 MB');
    });

    test('does not produce a negative size', () {
      expect(formatBytes(-1), '0 KB');
    });
  });

  group('DownloadRecord', () {
    DownloadRecord make({
      DownloadStatus status = DownloadStatus.complete,
      int size = 1000,
      int received = 1000,
    }) =>
        DownloadRecord(
          contentId: 'shiva_mahamrityunjaya',
          categoryId: 'shiva',
          title: 'Mahamrityunjaya Mantra',
          subtitle: 'Rigveda 7.59.12',
          fileName: 'shiva_mahamrityunjaya.mp3',
          status: status,
          createdAt: DateTime(2026, 3, 1),
          sizeBytes: size,
          receivedBytes: received,
        );

    test('progress is zero when the total is unknown', () {
      // An unknown Content-Length must render as indeterminate, not as 0% of
      // something — the UI branches on exactly this.
      expect(make(size: 0, received: 500).progress, 0);
    });

    test('progress is the received/total ratio', () {
      expect(make(size: 1000, received: 250).progress, closeTo(0.25, 0.0001));
    });

    test('isActive covers pending and downloading only', () {
      expect(make(status: DownloadStatus.pending).isActive, isTrue);
      expect(make(status: DownloadStatus.downloading).isActive, isTrue);
      expect(make(status: DownloadStatus.complete).isActive, isFalse);
      expect(make(status: DownloadStatus.failed).isActive, isFalse);
    });

    test('survives a JSON round-trip', () {
      final DownloadRecord original = make();
      expect(DownloadRecord.fromJson(original.toJson()), original);
    });

    test('stores a file name, never an absolute path', () {
      // An absolute path would go stale when iOS rewrites the app container,
      // making every download appear to vanish.
      final DownloadRecord record = make();
      expect(record.fileName, isNot(contains('/')));
      expect(record.fileName, isNot(contains(r'\')));
    });
  });

  group('Reminder', () {
    test('each kind has a distinct notification id', () {
      // Colliding ids would make one reminder silently replace another.
      final Set<int> ids = ReminderKind.values.map((ReminderKind k) => k.id).toSet();
      expect(ids.length, ReminderKind.values.length);
    });

    test('defaults are off', () {
      for (final ReminderKind kind in ReminderKind.values) {
        expect(Reminder.defaults(kind).enabled, isFalse);
      }
    });

    test('storageValue is zero-padded and locale independent', () {
      const Reminder reminder = Reminder(
        kind: ReminderKind.morning,
        enabled: true,
        time: TimeOfDay(hour: 7, minute: 5),
      );
      expect(reminder.storageValue, '07:05');
    });

    test('survives a JSON round-trip', () {
      const Reminder original = Reminder(
        kind: ReminderKind.evening,
        enabled: true,
        time: TimeOfDay(hour: 19, minute: 30),
      );
      expect(Reminder.fromJson(original.toJson()), original);
    });

    test('a malformed time falls back to the kind default', () {
      final Reminder parsed = Reminder.fromJson(<String, dynamic>{
        'kind': 'morning',
        'enabled': true,
        'time': 'not-a-time',
      });
      expect(parsed.time, ReminderKind.morning.defaultTime);
    });
  });

  group('ReminderSettings', () {
    test('defaults contain every kind, all disabled', () {
      final ReminderSettings settings = ReminderSettings.defaults();
      expect(settings.reminders.length, ReminderKind.values.length);
      expect(settings.anyEnabled, isFalse);
      expect(settings.enabledCount, 0);
    });

    test('withReminder replaces only the targeted kind', () {
      final ReminderSettings settings = ReminderSettings.defaults().withReminder(
        const Reminder(
          kind: ReminderKind.morning,
          enabled: true,
          time: TimeOfDay(hour: 6, minute: 0),
        ),
      );

      expect(settings[ReminderKind.morning].enabled, isTrue);
      expect(settings[ReminderKind.evening].enabled, isFalse);
      expect(settings.enabledCount, 1);
    });

    test('survives a JSON round-trip', () {
      final ReminderSettings original = ReminderSettings.defaults().withReminder(
        const Reminder(
          kind: ReminderKind.dailyShloka,
          enabled: true,
          time: TimeOfDay(hour: 8, minute: 45),
        ),
      );
      expect(ReminderSettings.fromJson(original.toJson()), original);
    });

    test('a corrupt entry does not lose the other reminders', () {
      final ReminderSettings parsed = ReminderSettings.fromJson(<dynamic>[
        <String, dynamic>{'kind': 'morning', 'enabled': true, 'time': '07:00'},
        'this is not a reminder',
      ]);

      expect(parsed[ReminderKind.morning].enabled, isTrue);
      expect(parsed.reminders.length, ReminderKind.values.length);
    });
  });
}
