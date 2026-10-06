import 'package:flutter_test/flutter_test.dart';
import 'package:vedamrita/shared/models/category_model.dart';
import 'package:vedamrita/shared/models/content_model.dart';
import 'package:vedamrita/shared/repositories/seed_data_source.dart';

/// Integrity checks on the bundled scripture.
///
/// The seed JSON is hand-authored, so these guard the mistakes a human makes:
/// a duplicate id, a category id that does not exist, an empty Sanskrit field,
/// a missing Gujarati translation. Each of those ships a visibly broken screen
/// while the code around it stays perfectly correct.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late SeedDataSource seed;
  late List<CategoryModel> categories;
  late List<ContentModel> content;

  setUpAll(() async {
    seed = SeedDataSource();
    categories = await seed.loadCategories();
    content = await seed.loadContent();
  });

  group('categories', () {
    test('every category file loads', () {
      // A hardcoded count on purpose: a content file dropped from
      // `SeedDataSource._contentFiles`, or a category deleted from the JSON by
      // a bad merge, fails here rather than as a quietly smaller Library.
      // Update it deliberately when a category is added.
      expect(categories.length, 14);
    });

    test('ids are unique', () {
      final Set<String> ids = categories.map((CategoryModel c) => c.id).toSet();
      expect(ids.length, categories.length);
    });

    test('every category has a title, subtitle and emoji', () {
      for (final CategoryModel category in categories) {
        expect(category.title, isNotEmpty, reason: '${category.id} has no title');
        expect(category.subtitle, isNotEmpty, reason: '${category.id} has no subtitle');
        expect(category.emoji, isNotEmpty, reason: '${category.id} has no emoji');
      }
    });

    test('every category actually has content', () {
      // A category card advertising "0 items" that opens onto an empty screen
      // is the single most visible way this dataset can be wrong.
      for (final CategoryModel category in categories) {
        expect(
          category.contentCount,
          greaterThan(0),
          reason: '${category.id} has no content',
        );
      }
    });

    test('sort order is unique and ascending', () {
      final List<int> orders = categories.map((CategoryModel c) => c.order).toList();
      expect(orders, orderedEquals(List<int>.from(orders)..sort()));
      expect(orders.toSet().length, orders.length);
    });
  });

  group('content', () {
    test('ids are unique across every file', () {
      final Set<String> ids = content.map((ContentModel c) => c.id).toSet();
      expect(ids.length, content.length, reason: 'duplicate content id in seed data');
    });

    test('every item points at a real category', () {
      final Set<String> categoryIds = categories.map((CategoryModel c) => c.id).toSet();
      for (final ContentModel item in content) {
        expect(
          categoryIds,
          contains(item.categoryId),
          reason: '${item.id} references unknown category "${item.categoryId}"',
        );
      }
    });

    test('every item has a title and Sanskrit text', () {
      for (final ContentModel item in content) {
        expect(item.title, isNotEmpty, reason: '${item.id} has no title');
        expect(
          item.translations.sanskrit,
          isNotEmpty,
          reason: '${item.id} has no Sanskrit',
        );
      }
    });

    test('every item has both Hindi and Gujarati meanings', () {
      // Three-script coverage is the app's core promise. A missing Gujarati
      // meaning renders as a silently absent section, which looks like a bug
      // to the user rather than missing data.
      for (final ContentModel item in content) {
        expect(
          item.translations.hindiMeaning,
          isNotEmpty,
          reason: '${item.id} is missing its Hindi meaning',
        );
        expect(
          item.translations.gujaratiMeaning,
          isNotEmpty,
          reason: '${item.id} is missing its Gujarati meaning',
        );
      }
    });

    test('at least one shloka is eligible for the daily rotation', () {
      expect(content.any((ContentModel c) => c.isDaily), isTrue);
    });

    test('search haystacks are non-empty so nothing is unfindable', () {
      for (final ContentModel item in content) {
        expect(item.searchHaystack, isNotEmpty, reason: '${item.id} is unsearchable');
      }
    });

    test('a round-trip through JSON preserves the model', () {
      for (final ContentModel item in content.take(20)) {
        expect(ContentModel.fromJson(item.toJson()), item);
      }
    });
  });

  group('daily quotes', () {
    test('load with all fields populated', () async {
      final List<DailyQuote> quotes = await seed.loadQuotes();
      expect(quotes, isNotEmpty);

      for (final DailyQuote quote in quotes) {
        expect(quote.text, isNotEmpty);
        expect(quote.hindi, isNotEmpty);
        expect(quote.gujarati, isNotEmpty);
        expect(quote.source, isNotEmpty);
      }
    });
  });
}
