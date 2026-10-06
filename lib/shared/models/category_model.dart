import 'package:flutter/foundation.dart';

import '../../core/extensions/string_extensions.dart';

/// A Library category — a deity, scripture or occasion that groups content.
///
/// Mirrors a document in the Firestore `categories` collection and is also the
/// shape stored in the Hive `box_categories` cache, so one parser serves both.
@immutable
class CategoryModel {
  const CategoryModel({
    required this.id,
    required this.title,
    required this.subtitle,
    required this.description,
    required this.emoji,
    required this.order,
    this.imageUrl,
    this.contentCount = 0,
    this.isFeatured = false,
    this.tags = const <String>[],
  });

  /// Stable slug, e.g. `hanuman`. Also the Firestore document id and the key
  /// into [AppColors.deityGradients].
  final String id;

  /// Display name, e.g. `Hanuman`.
  final String title;

  /// One-line descriptor shown under the title on cards.
  final String subtitle;

  /// Longer text shown at the top of the category screen.
  final String description;

  /// Rendered when no [imageUrl] is available — which is the normal case until
  /// artwork is uploaded to Storage. Keeps the Library visually rich offline.
  final String emoji;

  /// Sort position in the Library grid.
  final int order;

  final String? imageUrl;
  final int contentCount;
  final bool isFeatured;

  /// Alternate names used by search: `bajrangbali`, `maruti`, …
  final List<String> tags;

  /// Pre-folded search haystack. Computed rather than stored so it can never
  /// drift out of sync with the fields it is derived from.
  String get searchHaystack =>
      <String>[title, subtitle, id.replaceAll('_', ' '), ...tags].join(' ').searchKey;

  factory CategoryModel.fromJson(Map<String, dynamic> json) => CategoryModel(
        id: json['id'] as String,
        title: json['title'] as String? ?? '',
        subtitle: json['subtitle'] as String? ?? '',
        description: json['description'] as String? ?? '',
        emoji: json['emoji'] as String? ?? '🕉',
        order: (json['order'] as num?)?.toInt() ?? 0,
        imageUrl: json['imageUrl'] as String?,
        contentCount: (json['contentCount'] as num?)?.toInt() ?? 0,
        isFeatured: json['isFeatured'] as bool? ?? false,
        tags: (json['tags'] as List<dynamic>?)?.cast<String>() ?? const <String>[],
      );

  /// Builds from a Firestore document whose id lives outside `data()`.
  factory CategoryModel.fromFirestore(String id, Map<String, dynamic> data) =>
      CategoryModel.fromJson(<String, dynamic>{...data, 'id': id});

  Map<String, dynamic> toJson() => <String, dynamic>{
        'id': id,
        'title': title,
        'subtitle': subtitle,
        'description': description,
        'emoji': emoji,
        'order': order,
        'imageUrl': imageUrl,
        'contentCount': contentCount,
        'isFeatured': isFeatured,
        'tags': tags,
      };

  CategoryModel copyWith({int? contentCount}) => CategoryModel(
        id: id,
        title: title,
        subtitle: subtitle,
        description: description,
        emoji: emoji,
        order: order,
        imageUrl: imageUrl,
        contentCount: contentCount ?? this.contentCount,
        isFeatured: isFeatured,
        tags: tags,
      );

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is CategoryModel &&
          other.id == id &&
          other.title == title &&
          other.contentCount == contentCount &&
          other.order == order;

  @override
  int get hashCode => Object.hash(id, title, contentCount, order);

  @override
  String toString() => 'CategoryModel($id, $title, $contentCount items)';
}
