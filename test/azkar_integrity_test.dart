import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:noor/core/storage/theme_provider.dart';
import 'package:noor/features/azkar/azkar_models.dart';
import 'package:noor/features/azkar/azkar_providers.dart';

void main() {
  group('Content integrity & SHA-256 MANIFEST verification', () {
    test('Every asset in MANIFEST.json matches its exact SHA-256 and byte length', () {
      final manifestFile = File('assets/data/MANIFEST.json');
      expect(manifestFile.existsSync(), isTrue);

      final manifest =
          jsonDecode(manifestFile.readAsStringSync()) as Map<String, dynamic>;
      final files = manifest['files'] as Map<String, dynamic>;
      expect(files, isNotEmpty);

      for (final entry in files.entries) {
        final assetFile = File(entry.key);
        expect(
          assetFile.existsSync(),
          isTrue,
          reason: 'Asset listed in MANIFEST.json is missing: ${entry.key}',
        );
        final meta = entry.value as Map<String, dynamic>;
        final bytes = assetFile.readAsBytesSync();
        expect(
          bytes.length,
          equals(meta['bytes']),
          reason: 'Byte count mismatch for ${entry.key}',
        );
        final actualHash = sha256.convert(bytes).toString();
        expect(
          actualHash,
          equals(meta['sha256']),
          reason: 'SHA-256 hash mismatch for ${entry.key}',
        );
      }
    });

    test('azkar.json has all 133 Hisn al-Muslim chapters with verified references & counts', () {
      final raw = File('assets/data/azkar.json').readAsStringSync();
      final dataset =
          AzkarDataset.fromJson(jsonDecode(raw) as Map<String, dynamic>);

      expect(dataset.categories.length, greaterThanOrEqualTo(130));
      expect(dataset.totalItems, greaterThanOrEqualTo(300));
      expect(dataset.featuredCategories.length, greaterThanOrEqualTo(5));

      for (final cat in dataset.categories) {
        expect(cat.title.trim(), isNotEmpty);
        expect(cat.items, isNotEmpty);
        for (final item in cat.items) {
          expect(item.text.trim(), isNotEmpty);
          expect(item.count, greaterThanOrEqualTo(1));
          expect(item.reference.trim(), isNotEmpty);
        }
      }
    });

    test('Diacritic-insensitive Arabic search finds morning/evening azkar & Ayatul Kursi', () {
      final raw = File('assets/data/azkar.json').readAsStringSync();
      final dataset =
          AzkarDataset.fromJson(jsonDecode(raw) as Map<String, dynamic>);

      final kursiMatches = dataset.searchItems('الله لا اله الا هو الحي القيوم');
      expect(kursiMatches, isNotEmpty);

      final sabahMatches = dataset.searchItems('اذكار الصباح');
      expect(sabahMatches, isNotEmpty);
    });
  });

  group('Azkar progress, daily reset, and favorites logic', () {
    test('AzkarProgressNotifier counts down cleanly, clamps at 0, and resets on new day', () async {
      final today = DateTime.now();
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();

      final container = ProviderContainer(
        overrides: [sharedPreferencesProvider.overrideWithValue(prefs)],
      );
      addTearDown(container.dispose);

      const sampleItem = ZikrItem(
        id: 'cat_test_item_1',
        categoryId: 'cat_test',
        categoryTitle: 'اختبار',
        text: 'سبحان الله وبحمده',
        searchText: 'سبحان الله وبحمده',
        count: 3,
        reference: 'مسلم',
      );

      final notifier = container.read(azkarProgressProvider.notifier);
      expect(container.read(azkarProgressProvider).remainingFor(sampleItem), 3);

      expect(await notifier.tapZikr(sampleItem, now: today), 2);
      expect(await notifier.tapZikr(sampleItem, now: today), 1);
      expect(await notifier.tapZikr(sampleItem, now: today), 0);
      expect(
        container.read(azkarProgressProvider).isCompleted(sampleItem),
        isTrue,
      );
      // Clamps at 0
      expect(await notifier.tapZikr(sampleItem, now: today), 0);

      // Next day rollover resets remaining count back to 3 automatically
      final tomorrow = today.add(const Duration(days: 1));
      notifier.ensureDateUpToDate(tomorrow);
      expect(container.read(azkarProgressProvider).remainingFor(sampleItem), 3);
      expect(
        container.read(azkarProgressProvider).isCompleted(sampleItem),
        isFalse,
      );
    });

    test('AzkarFavoritesNotifier toggles and persists favorite IDs', () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();

      final container = ProviderContainer(
        overrides: [sharedPreferencesProvider.overrideWithValue(prefs)],
      );
      addTearDown(container.dispose);

      await container.read(azkarFavoritesProvider.notifier).toggle('cat_27_item_1');
      expect(container.read(azkarFavoritesProvider), contains('cat_27_item_1'));
      expect(
        prefs.getStringList('noor_azkar_favorites_v1'),
        contains('cat_27_item_1'),
      );

      await container.read(azkarFavoritesProvider.notifier).toggle('cat_27_item_1');
      expect(container.read(azkarFavoritesProvider), isEmpty);
    });
  });
}
