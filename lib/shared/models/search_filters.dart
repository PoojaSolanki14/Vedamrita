import 'package:flutter/foundation.dart';

/// How results are ordered.
enum SearchSort {
  /// Best match first — exact title, then prefix, then contains, then body.
  relevance('Best match'),
  title('Title A–Z'),
  category('Category');

  const SearchSort(this.label);

  final String label;
}

/// Active search refinements.
///
/// Modelled as one immutable value so the whole filter state can be compared,
/// persisted and reset atomically — and so Riverpod's `==` update filter can
/// skip a rebuild when nothing actually changed.
@immutable
class SearchFilters {
  const SearchFilters({
    this.categoryId,
    this.favoritesOnly = false,
    this.withAudioOnly = false,
    this.downloadedOnly = false,
    this.sort = SearchSort.relevance,
  });

  /// Restrict to one category, or null for all.
  final String? categoryId;

  final bool favoritesOnly;
  final bool withAudioOnly;
  final bool downloadedOnly;
  final SearchSort sort;

  /// How many refinements are active. Sort is excluded — it always has a value,
  /// so counting it would show a permanent "1" on the filter badge.
  int get activeCount =>
      (categoryId != null ? 1 : 0) +
      (favoritesOnly ? 1 : 0) +
      (withAudioOnly ? 1 : 0) +
      (downloadedOnly ? 1 : 0);

  bool get isActive => activeCount > 0 || sort != SearchSort.relevance;

  SearchFilters copyWith({
    String? categoryId,
    bool clearCategory = false,
    bool? favoritesOnly,
    bool? withAudioOnly,
    bool? downloadedOnly,
    SearchSort? sort,
  }) =>
      SearchFilters(
        categoryId: clearCategory ? null : (categoryId ?? this.categoryId),
        favoritesOnly: favoritesOnly ?? this.favoritesOnly,
        withAudioOnly: withAudioOnly ?? this.withAudioOnly,
        downloadedOnly: downloadedOnly ?? this.downloadedOnly,
        sort: sort ?? this.sort,
      );

  static const SearchFilters none = SearchFilters();

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is SearchFilters &&
          other.categoryId == categoryId &&
          other.favoritesOnly == favoritesOnly &&
          other.withAudioOnly == withAudioOnly &&
          other.downloadedOnly == downloadedOnly &&
          other.sort == sort;

  @override
  int get hashCode =>
      Object.hash(categoryId, favoritesOnly, withAudioOnly, downloadedOnly, sort);
}
