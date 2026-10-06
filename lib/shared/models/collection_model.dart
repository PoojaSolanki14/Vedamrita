import 'package:flutter/material.dart';

import '../../core/extensions/string_extensions.dart';
import '../../core/theme/app_colors.dart';

/// A curated set of shlokas grouped by theme rather than by deity.
///
/// This is the piece the Library cannot express. Categories answer "who is this
/// about"; collections answer "what is this *for*" — before an exam, in
/// bereavement, when you have one minute. The same verse can belong to several,
/// which is exactly why collections are a separate axis and not a second
/// category field.
@immutable
class CollectionModel {
  const CollectionModel({
    required this.id,
    required this.title,
    required this.subtitle,
    required this.description,
    required this.emoji,
    required this.order,
    required this.contentIds,
    this.gradient = const <Color>[],
    this.isFeatured = false,
  });

  final String id;
  final String title;
  final String subtitle;
  final String description;
  final String emoji;
  final int order;

  /// Ordered content ids. Order is editorial and meaningful — "Beginner's Path"
  /// is a sequence, not a set — so it is preserved exactly as authored.
  final List<String> contentIds;

  /// Two-stop gradient. Falls back to the app default when unspecified.
  final List<Color> gradient;

  final bool isFeatured;

  int get itemCount => contentIds.length;

  List<Color> get colors => gradient.length >= 2 ? gradient : AppColors.defaultGradient;

  String get searchHaystack =>
      <String>[title, subtitle, description].join(' ').searchKey;

  factory CollectionModel.fromJson(Map<String, dynamic> json) => CollectionModel(
        id: json['id'] as String,
        title: json['title'] as String? ?? '',
        subtitle: json['subtitle'] as String? ?? '',
        description: json['description'] as String? ?? '',
        emoji: json['emoji'] as String? ?? '🕉',
        order: (json['order'] as num?)?.toInt() ?? 0,
        contentIds:
            (json['contentIds'] as List<dynamic>?)?.cast<String>() ?? const <String>[],
        gradient: _parseGradient(json['gradient']),
        isFeatured: json['isFeatured'] as bool? ?? false,
      );

  /// Parses `["#RRGGBB", "#RRGGBB"]`. A malformed entry yields an empty list,
  /// which [colors] turns into the default gradient rather than a crash.
  static List<Color> _parseGradient(Object? raw) {
    if (raw is! List<dynamic>) return const <Color>[];

    final List<Color> parsed = <Color>[];
    for (final dynamic value in raw) {
      if (value is! String) continue;
      final String hex = value.replaceFirst('#', '');
      if (hex.length != 6) continue;
      final int? rgb = int.tryParse(hex, radix: 16);
      if (rgb != null) parsed.add(Color(0xFF000000 | rgb));
    }
    return parsed.length >= 2 ? parsed : const <Color>[];
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
        'id': id,
        'title': title,
        'subtitle': subtitle,
        'description': description,
        'emoji': emoji,
        'order': order,
        'contentIds': contentIds,
        'isFeatured': isFeatured,
      };

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is CollectionModel && other.id == id && other.contentIds.length == contentIds.length;

  @override
  int get hashCode => Object.hash(id, contentIds.length);
}
