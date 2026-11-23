/// Strips Arabic tashkeel/diacritics and normalizes Alef/Ya/Ta-Marbuta for search.
String normalizeArabicForSearch(String input) {
  var s = input.replaceAll(RegExp(r'[\u064B-\u065F\u0670\u0640]'), '');
  s = s
      .replaceAll('أ', 'ا')
      .replaceAll('إ', 'ا')
      .replaceAll('آ', 'ا')
      .replaceAll('ٱ', 'ا')
      .replaceAll('ى', 'ي')
      .replaceAll('ة', 'ه');
  return s.replaceAll(RegExp(r'\s+'), ' ').trim();
}

class ZikrItem {
  const ZikrItem({
    required this.id,
    required this.categoryId,
    required this.categoryTitle,
    required this.text,
    required this.searchText,
    required this.count,
    required this.reference,
    this.fadl,
  });

  factory ZikrItem.fromJson(
    Map<String, dynamic> json, {
    required String categoryId,
    required String categoryTitle,
  }) {
    final text = json['text'] as String;
    return ZikrItem(
      id: json['id'] as String,
      categoryId: categoryId,
      categoryTitle: categoryTitle,
      text: text,
      searchText: (json['searchText'] as String?) ??
          normalizeArabicForSearch(text),
      count: (json['count'] as num).toInt(),
      reference: json['reference'] as String,
      fadl: json['fadl'] as String?,
    );
  }

  final String id;
  final String categoryId;
  final String categoryTitle;
  final String text;
  final String searchText;
  final int count;
  final String reference;
  final String? fadl;
}

class AzkarCategory {
  const AzkarCategory({
    required this.id,
    required this.chapterNumber,
    required this.title,
    required this.searchTitle,
    required this.featuredRank,
    required this.items,
  });

  factory AzkarCategory.fromJson(Map<String, dynamic> json) {
    final id = json['id'] as String;
    final title = json['title'] as String;
    final rawItems = json['items'] as List<dynamic>;
    return AzkarCategory(
      id: id,
      chapterNumber: (json['chapterNumber'] as num).toInt(),
      title: title,
      searchTitle: (json['searchTitle'] as String?) ??
          normalizeArabicForSearch(title),
      featuredRank: (json['featuredRank'] as num?)?.toInt() ?? 999,
      items: [
        for (final raw in rawItems)
          ZikrItem.fromJson(
            raw as Map<String, dynamic>,
            categoryId: id,
            categoryTitle: title,
          ),
      ],
    );
  }

  final String id;
  final int chapterNumber;
  final String title;
  final String searchTitle;
  final int featuredRank;
  final List<ZikrItem> items;
}

class AzkarDataset {
  const AzkarDataset({
    required this.source,
    required this.license,
    required this.categories,
  });

  factory AzkarDataset.fromJson(Map<String, dynamic> json) {
    final rawCats = json['categories'] as List<dynamic>;
    return AzkarDataset(
      source: json['source'] as String? ?? 'حصن المسلم',
      license: json['license'] as String? ?? 'MIT',
      categories: [
        for (final raw in rawCats)
          AzkarCategory.fromJson(raw as Map<String, dynamic>),
      ],
    );
  }

  final String source;
  final String license;
  final List<AzkarCategory> categories;

  int get totalItems =>
      categories.fold<int>(0, (sum, cat) => sum + cat.items.length);

  AzkarCategory? findCategory(String id) {
    for (final c in categories) {
      if (c.id == id) return c;
    }
    return null;
  }

  List<ZikrItem> searchItems(String query) {
    final norm = normalizeArabicForSearch(query);
    if (norm.isEmpty) return const [];
    final results = <ZikrItem>[];
    for (final c in categories) {
      for (final item in c.items) {
        if (item.searchText.contains(norm) || c.searchTitle.contains(norm)) {
          results.add(item);
        }
      }
    }
    return results;
  }

  List<AzkarCategory> get featuredCategories {
    final list = categories.where((c) => c.featuredRank < 999).toList();
    list.sort((a, b) => a.featuredRank.compareTo(b.featuredRank));
    return list;
  }
}
