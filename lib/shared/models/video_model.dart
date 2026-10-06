import 'package:flutter/foundation.dart';

import '../../core/extensions/string_extensions.dart';

/// What a video is *for*, so the section can group them.
///
/// A recitation to chant along with and a twenty-minute discourse are both
/// useful and are not interchangeable — someone opening the Chalisa at 6am
/// wants the first and would be annoyed by the second.
enum VideoKind {
  recitation('Recitation', 'Chant along'),
  bhajan('Bhajan', 'Sung devotionally'),
  explanation('Meaning', 'What the verse says'),
  learn('Learn to say it', 'Word by word, slowly');

  const VideoKind(this.label, this.description);

  final String label;
  final String description;

  static VideoKind fromId(String? id) => VideoKind.values.firstWhere(
        (VideoKind k) => k.name == id,
        orElse: () => VideoKind.recitation,
      );
}

/// One YouTube video attached to a shloka.
///
/// ## Why only the id is stored
///
/// The authored JSON carries a full YouTube URL because that is what a human
/// pastes, and [YoutubeVideo.fromJson] reduces it to the eleven-character id.
/// Storing the URL would mean re-parsing it on every build, and would let two
/// spellings of the same video — `youtu.be/X`, `watch?v=X`, `shorts/X` — sit in
/// the file as if they were different videos.
@immutable
class YoutubeVideo {
  const YoutubeVideo({
    required this.id,
    required this.title,
    this.channel,
    this.kind = VideoKind.recitation,
    this.durationLabel,
    this.startSeconds,
  });

  /// The YouTube video id, e.g. `dQw4w9WgXcQ`.
  final String id;

  final String title;

  /// Whose recording it is. Shown because attribution is the least this app can
  /// do for a recitation it did not make.
  final String? channel;

  final VideoKind kind;

  /// Free text like `9:24`, authored rather than fetched — reading real
  /// durations would mean a YouTube Data API key, a quota, and a network call
  /// before the section can render.
  final String? durationLabel;

  /// Where to start, for a video whose relevant part is not at the beginning.
  final int? startSeconds;

  String get thumbnailUrl => 'https://img.youtube.com/vi/$id/hqdefault.jpg';

  bool get isUsable => id.length == 11 && title.isNotBlank;

  /// Extracts the id from anything a human is likely to paste.
  ///
  /// Handles `youtu.be/ID`, `watch?v=ID`, `embed/ID`, `shorts/ID`, `live/ID`
  /// and a bare id. Returns an empty string when it cannot find one, which the
  /// loader treats as a dropped row — a half-parsed id would render a player
  /// that fails at runtime instead of a file that fails review.
  static String parseId(String raw) {
    final String value = raw.trim();
    if (value.isEmpty) return '';

    // A bare id.
    if (RegExp(r'^[A-Za-z0-9_-]{11}$').hasMatch(value)) return value;

    final Uri? uri = Uri.tryParse(value);
    if (uri == null) return '';

    if (uri.host.contains('youtu.be')) {
      final String id = uri.pathSegments.isEmpty ? '' : uri.pathSegments.first;
      return _valid(id) ? id : '';
    }

    if (uri.host.contains('youtube.com')) {
      final String? query = uri.queryParameters['v'];
      if (query != null && _valid(query)) return query;

      // `/embed/ID`, `/shorts/ID`, `/live/ID`, `/v/ID`
      for (int i = 0; i < uri.pathSegments.length - 1; i++) {
        const Set<String> holders = <String>{'embed', 'shorts', 'live', 'v'};
        if (holders.contains(uri.pathSegments[i])) {
          final String id = uri.pathSegments[i + 1];
          if (_valid(id)) return id;
        }
      }
    }

    return '';
  }

  static bool _valid(String id) => RegExp(r'^[A-Za-z0-9_-]{11}$').hasMatch(id);

  factory YoutubeVideo.fromJson(Map<String, dynamic> json) => YoutubeVideo(
        // Accepts either a pasted URL or an id, so the authoring file can hold
        // whatever was copied out of the browser.
        id: parseId('${json['url'] ?? json['id'] ?? ''}'),
        title: json['title'] as String? ?? '',
        channel: json['channel'] as String?,
        kind: VideoKind.fromId(json['kind'] as String?),
        durationLabel: json['duration'] as String?,
        startSeconds: (json['start'] as num?)?.toInt(),
      );

  Map<String, dynamic> toJson() => <String, dynamic>{
        'id': id,
        'title': title,
        if (channel != null) 'channel': channel,
        'kind': kind.name,
        if (durationLabel != null) 'duration': durationLabel,
        if (startSeconds != null) 'start': startSeconds,
      };

  @override
  bool operator ==(Object other) =>
      identical(this, other) || other is YoutubeVideo && other.id == id;

  @override
  int get hashCode => id.hashCode;
}

/// Videos attached to one thing — a shloka, or a whole category.
///
/// ## Why both
///
/// The first video added was a Hanuman Chalisa recitation, which belongs to a
/// specific verse and nothing else. Most devotional video does not work that
/// way: a Gujarati bhajan like *Rang Bhini Radha* or a garba like *Aave
/// Joganiyu* is *about* Krishna or the Devi without being a recitation of any
/// particular shloka in this corpus.
///
/// Forcing those onto a verse would have meant either inventing a link the
/// listener would find arbitrary, or leaving them out. So an attachment names
/// exactly one of the two, and the UI reads whichever it has: the reader shows
/// a verse's own videos, the category screen shows the category's, and the
/// Watch tab shows both under the same heading.
@immutable
class VideoAttachment {
  const VideoAttachment({
    required this.videos,
    this.contentId,
    this.categoryId,
  });

  /// The shloka these belong to, or null for a category attachment.
  final String? contentId;

  /// The category these belong to, or null for a shloka attachment.
  final String? categoryId;

  final List<YoutubeVideo> videos;

  bool get isEmpty => videos.isEmpty;

  /// An attachment naming neither, or both, is malformed. The loader drops it
  /// rather than guessing which one was meant.
  bool get isUsable =>
      !isEmpty && (contentId == null) != (categoryId == null);

  factory VideoAttachment.fromJson(Map<String, dynamic> json) {
    final String? content = json['contentId'] as String?;
    final String? category = json['categoryId'] as String?;

    return VideoAttachment(
      contentId: (content?.isEmpty ?? true) ? null : content,
      categoryId: (category?.isEmpty ?? true) ? null : category,
      videos: <YoutubeVideo>[
        for (final dynamic v in (json['videos'] as List<dynamic>?) ?? const <dynamic>[])
          if (v is Map<dynamic, dynamic>)
            YoutubeVideo.fromJson(v.cast<String, dynamic>()),
      ].where((YoutubeVideo v) => v.isUsable).toList(growable: false),
    );
  }
}
