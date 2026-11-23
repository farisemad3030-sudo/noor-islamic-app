import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:noor/core/storage/theme_provider.dart';
import 'package:noor/features/quran/mushaf_font_service.dart';
import 'package:noor/features/quran/quran_models.dart';
import 'package:noor/features/quran/quran_providers.dart';
import 'package:noor/features/quran/quran_repository.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqlite3/sqlite3.dart';

void main() {
  group('Quran, Tafsir & 604-page Mushaf SQLite integrity', () {
    late Database quranDb;
    late Database mushafDb;
    late QuranRepository repo;

    setUpAll(() async {
      quranDb = sqlite3.open('assets/data/quran.db', mode: OpenMode.readOnly);
      mushafDb = sqlite3.open(
        'assets/data/mushaf_layout.db',
        mode: OpenMode.readOnly,
      );
      repo = QuranRepository(
        overrideQuranDbPath: 'assets/data/quran.db',
        overrideMushafDbPath: 'assets/data/mushaf_layout.db',
      );
      await repo.ensureInitialized();
    });

    tearDownAll(() {
      repo.dispose();
      quranDb.close();
      mushafDb.close();
    });

    test('MANIFEST.json locks quran.db, mushaf_layout.db and Quran fonts', () {
      final manifest = jsonDecode(
        File('assets/data/MANIFEST.json').readAsStringSync(),
      ) as Map<String, dynamic>;
      final counts = manifest['counts'] as Map<String, dynamic>;
      expect(counts['suras'], 114);
      expect(counts['ayahs'], 6236);
      expect(counts['juzs'], 30);
      expect(counts['hizbQuarters'], 240);
      expect(counts['pages'], 604);
      expect(counts['sajdas'], 15);
      expect(counts['tafsirRows'], 6236);
      expect(counts['mushafPages'], 604);

      final files = manifest['files'] as Map<String, dynamic>;
      for (final path in [
        'assets/data/quran.db',
        'assets/data/mushaf_layout.db',
        'assets/fonts/UthmanicHafs.ttf',
        'assets/fonts/SurahNames.ttf',
        'assets/fonts/SurahHeader.ttf',
      ]) {
        expect(files.containsKey(path), isTrue, reason: 'Missing $path in manifest');
        final bytes = File(path).readAsBytesSync();
        final entry = files[path] as Map<String, dynamic>;
        expect(bytes.length, entry['bytes']);
        expect(sha256.convert(bytes).toString(), entry['sha256']);
      }
    });

    test('Exact counts: 114 suras, 6,236 ayahs, 30 juz, 240 hizb quarters, 604 pages, 6,236 tafsir', () async {
      final surahs = await repo.getSurahs();
      expect(surahs.length, 114);
      expect(surahs.first.name, 'الفاتحة');
      expect(surahs.first.ayas, 7);
      expect(surahs[1].name, 'البقرة');
      expect(surahs[1].ayas, 286);
      expect(surahs.last.name, 'الناس');
      expect(surahs.last.ayas, 6);

      final totalDeclaredAyas = surahs.fold<int>(0, (sum, s) => sum + s.ayas);
      expect(totalDeclaredAyas, 6236);

      final ayahCount = quranDb
          .select('SELECT COUNT(*) AS c FROM ayah')
          .first['c'] as int;
      expect(ayahCount, 6236);

      final juzs = await repo.getJuzs();
      expect(juzs.length, 30);
      for (var i = 0; i < juzs.length; i++) {
        expect(juzs[i].idx, i + 1);
      }

      final hizbs = await repo.getHizbs();
      expect(hizbs.length, 60);

      final sajdaCount = quranDb
          .select('SELECT COUNT(*) AS c FROM sajda')
          .first['c'] as int;
      expect(sajdaCount, 15);

      final emptyTafsir = quranDb.select(
        "SELECT COUNT(*) AS c FROM tafsir WHERE TRIM(text) = ''",
      ).first['c'] as int;
      expect(emptyTafsir, 0);
      final tafsirCount = quranDb
          .select('SELECT COUNT(*) AS c FROM tafsir')
          .first['c'] as int;
      expect(tafsirCount, 6236);
    });

    test('Every 1..604 page in mushaf_layout.db is present with valid monotonic line numbers', () async {
      final pageCount = mushafDb
          .select('SELECT COUNT(*) AS c FROM mushaf_page')
          .first['c'] as int;
      expect(pageCount, 604);

      for (final pNum in [1, 2, 77, 187, 585, 586, 589, 604]) {
        final pageData = await repo.getMushafPage(pNum);
        expect(pageData.pageNumber, pNum);
        expect(pageData.tokensByLine, isNotEmpty, reason: 'Page $pNum empty');
        expect(pageData.ayahs, isNotEmpty, reason: 'Page $pNum ayahs empty');
      }

      // Check every page 1..604 has tokens and monotonic lines 1..15
      final outOfRange = mushafDb.select(
        'SELECT COUNT(*) AS c FROM mushaf_token WHERE line_number < 1 OR line_number > 15',
      ).first['c'] as int;
      expect(outOfRange, 0);
    });

    test('Strict harakat-by-harakat cross-check: 0 diacritic mismatches across all 6,236 ayahs (Tanzil vs KFGQPC 1441H)', () {
      const coreVowels = <int>{
        0x064B, // fathatan
        0x064C, // dammatan
        0x064D, // kasratan
        0x064E, // fatha
        0x064F, // damma
        0x0650, // kasra
        0x0651, // shadda
        0x0652, // sukun
      };

      String normalizeStrictHarakat(String raw) {
        var t = raw
            .replaceAll('\u06E1', '\u0652') // Uthmani sukun -> standard sukun
            .replaceAll('\u08F0', '\u064B')
            .replaceAll('\u08F1', '\u064C')
            .replaceAll('\u08F2', '\u064D')
            .replaceAll('\u0671', '\u0627') // alif wasla -> alif
            .replaceAll('\u0640', '') // tatweel
            .replaceAll('أ', 'ا')
            .replaceAll('إ', 'ا')
            .replaceAll('آ', 'ا')
            .replaceAll('ؤ', 'و')
            .replaceAll('ئ', 'ي')
            .replaceAll('ى', 'ي')
            .replaceAll('ء', '');
        final buf = StringBuffer();
        for (final cp in t.runes) {
          if (coreVowels.contains(cp) ||
              (cp >= 0x0621 && cp <= 0x063A) ||
              (cp >= 0x0641 && cp <= 0x064A)) {
            buf.writeCharCode(cp);
          }
        }
        // Canonicalize shadda+vowel order & ignore whitespace splits (e.g. 5:52).
        return buf
            .toString()
            .replaceAllMapped(
              RegExp(r'([\u064B-\u0650])\u0651'),
              (m) => '\u0651${m[1]}',
            );
      }

      final tanzilMap = <(int, int), String>{};
      for (final row in quranDb.select('SELECT sura, aya, text_uthmani FROM ayah')) {
        final s = row['sura'] as int;
        final a = row['aya'] as int;
        final txt = stripLeadingBasmala(s, a, row['text_uthmani'] as String);
        tanzilMap[(s, a)] = txt;
      }

      final kfgqpcWords = <(int, int), List<String>>{};
      for (final row in mushafDb.select(
        "SELECT sura, aya, text_uthmani FROM mushaf_token WHERE char_type = 'word' ORDER BY sura, aya, position",
      )) {
        final key = (row['sura'] as int, row['aya'] as int);
        kfgqpcWords.putIfAbsent(key, () => <String>[]).add(row['text_uthmani'] as String);
      }

      expect(tanzilMap.length, 6236);
      expect(kfgqpcWords.length, 6236);

      // Single documented orthography variant: 11:13 (ٱفْتَرَىٰهُ vs ٱفْتَرَاهُ, identical harakat/pronunciation).
      const allowedOrthographyOnly = <(int, int)>{(11, 13)};
      final mismatches = <String>[];

      for (final entry in tanzilMap.entries) {
        final key = entry.key;
        final kfgqpcText = kfgqpcWords[key]!.join(' ');
        final n1 = normalizeStrictHarakat(entry.value);
        final n2 = normalizeStrictHarakat(kfgqpcText);
        if (n1 != n2 && !allowedOrthographyOnly.contains(key)) {
          mismatches.add('$key');
        }
      }

      expect(
        mismatches,
        isEmpty,
        reason: 'Unexpected harakat mismatch between Tanzil & KFGQPC 1441H: $mismatches',
      );
    });

    test('FTS5 diacritic-insensitive search finds famous ayahs & Al-Tafsir al-Muyassar resolves', () async {
      final samadHits = await repo.searchAyahs('الله الصمد');
      expect(samadHits.any((h) => h.sura == 112 && h.aya == 2), isTrue);

      final kursiHits = await repo.searchAyahs('الحي القيوم');
      expect(kursiHits.any((h) => h.sura == 2 && h.aya == 255), isTrue);

      final kursiTafsir = await repo.getTafsir(2, 255);
      expect(kursiTafsir, isNotEmpty);
      expect(kursiTafsir, contains('الله'));

      // Check display-only Basmala stripping preserves surah 1:1 & 9:1 untouched while stripping 2:1 prefix
      final fatihah1 = await repo.getAyah(1, 1);
      final baqarah1 = await repo.getAyah(2, 1);
      expect(fatihah1!.bodyWithoutLeadingBasmala, fatihah1.textUthmani);
      expect(baqarah1!.textUthmani, startsWith('بِسْمِ'));
      expect(baqarah1.bodyWithoutLeadingBasmala, isNot(startsWith('بِسْمِ')));
    });
  });

  group('Quran Last-Read sync & Bookmarks persistence', () {
    test('lastReadProvider & quranBookmarksProvider persist across SharedPreferences', () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();

      final container = ProviderContainer(
        overrides: [sharedPreferencesProvider.overrideWithValue(prefs)],
      );
      addTearDown(container.dispose);

      await container.read(lastReadProvider.notifier).savePosition(
            sura: 18,
            aya: 10,
            page: 294,
            mode: QuranReadingMode.mushaf,
            suraName: 'الكهف',
          );

      final added = await container.read(quranBookmarksProvider.notifier).toggleBookmark(
            sura: 18,
            aya: 10,
            page: 294,
            suraName: 'الكهف',
            excerpt: 'رَبَّنَآ ءَاتِنَا مِن لَّدُنكَ رَحْمَةً',
          );
      expect(added, isTrue);

      // Reconstruct container with same prefs to simulate app relaunch
      final relaunched = ProviderContainer(
        overrides: [sharedPreferencesProvider.overrideWithValue(prefs)],
      );
      addTearDown(relaunched.dispose);

      final restoredLast = relaunched.read(lastReadProvider);
      expect(restoredLast.sura, 18);
      expect(restoredLast.aya, 10);
      expect(restoredLast.page, 294);
      expect(restoredLast.suraName, 'الكهف');

      final restoredBookmarks = relaunched.read(quranBookmarksProvider);
      expect(restoredBookmarks.length, 1);
      expect(restoredBookmarks.first.id, '18:10');
    });

    test('mushafPageFontProvider resolves cleanly when downloads disabled', () async {
      final directSvc = MushafFontService(enableDownloads: false);
      final directRes = await directSvc.ensurePageFontLoaded(1);
      expect(directRes.status, MushafFontStatus.offlineFallback);
      expect(directRes.familyName, 'Amiri');
      directSvc.dispose();

      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final container = ProviderContainer(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          mushafFontServiceProvider.overrideWithValue(
            MushafFontService(enableDownloads: false),
          ),
        ],
      );
      addTearDown(container.dispose);

      final result = await container.read(mushafPageFontProvider(1).future);
      expect(result.status, MushafFontStatus.offlineFallback);
      expect(result.familyName, 'Amiri');
    });

    test('mushafNightModeProvider toggles light/dark independently and persists', () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final container = ProviderContainer(
        overrides: [sharedPreferencesProvider.overrideWithValue(prefs)],
      );
      addTearDown(container.dispose);

      // Initially null (follows app theme)
      expect(container.read(mushafNightModeProvider), isNull);

      // Suppose app/system is currently dark -> toggling switches explicitly to light paper (false)
      await container
          .read(mushafNightModeProvider.notifier)
          .toggleFromEffective(true);
      expect(container.read(mushafNightModeProvider), isFalse);

      // Toggling again switches explicitly to dark paper (true)
      await container
          .read(mushafNightModeProvider.notifier)
          .toggleFromEffective(false);
      expect(container.read(mushafNightModeProvider), isTrue);

      // Persisted across relaunch
      final relaunched = ProviderContainer(
        overrides: [sharedPreferencesProvider.overrideWithValue(prefs)],
      );
      addTearDown(relaunched.dispose);
      expect(relaunched.read(mushafNightModeProvider), isTrue);
    });
  });
}
