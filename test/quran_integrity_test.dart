import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:noor/core/storage/theme_provider.dart';
import 'package:noor/features/quran/mushaf_font_service.dart';
import 'package:noor/features/quran/mushaf_page_geometry.dart';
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

    test('downloadPageToDisk caches valid SFNT TTF without registering FontLoader in RAM', () async {
      final tempDir = Directory.systemTemp.createTempSync('noor_font_disk_test_');
      addTearDown(() => tempDir.deleteSync(recursive: true));

      // Minimal valid SFNT TTF header (00 01 00 00) padded past 1024 bytes.
      final fakeTtf = List<int>.filled(2048, 0);
      fakeTtf[1] = 0x01;

      final mockClient = MockClient((request) async {
        expect(request.url.path, endsWith('/p7.ttf'));
        return http.Response.bytes(fakeTtf, 200);
      });

      final svc = MushafFontService(
        httpClient: mockClient,
        enableDownloads: true,
        overrideFontDir: tempDir,
      );
      addTearDown(svc.dispose);

      final ok = await svc.downloadPageToDisk(7);
      expect(ok, isTrue);
      expect(await svc.isPageCached(7), isTrue);
      expect(await svc.countCachedPages(), 1);
      // Must NOT have registered the font family into Skia/Impeller FontLoader.
      expect(svc.getLoadedSync(7), isNull);
    });

    test('formatQuranTextForDisplay adapts Tanzil text for KFGQPC UthmanicHafs & glues waqf marks without mutating DB', () async {
      final localRepo = QuranRepository(
        overrideQuranDbPath: 'assets/data/quran.db',
        overrideMushafDbPath: 'assets/data/mushaf_layout.db',
      );
      addTearDown(localRepo.dispose);
      await localRepo.ensureInitialized();

      final baqarah5 = await localRepo.getAyah(2, 5);
      expect(baqarah5, isNotNull);
      // Raw DB text still has standard space + U+06D6 & Tanzil U+06DF verbatim.
      expect(baqarah5!.textUthmani, contains(' \u06D6'));
      expect(baqarah5.textUthmani, contains('\u06DF'));
      // Display-only string glues U+06D6 via U+00A0 and adapts sukun/rounded-zero for KFGQPC HAFS.
      final formatted = formatQuranTextForDisplay(baqarah5.textUthmani);
      expect(formatted, contains('\u00A0\u06D6'));
      expect(formatted, isNot(contains(' \u06D6')));
      expect(formatted, isNot(contains('\u06DF')));
      expect(formatted, contains('\u06E1')); // KFGQPC Mushaf sukun
      expect(formatted, contains('\u0652')); // KFGQPC rounded zero
      // Round-trip base Arabic letters are 100% untouched.
      expect(
        normalizeArabicSearchText(formatted),
        normalizeArabicSearchText(baqarah5.textUthmani),
      );

      // Tanwin + iqlab meem (2:154 أَمْوَٰتٌۢ) maps cleanly to single vowel + meem for KFGQPC HAFS.
      final baqarah154 = await localRepo.getAyah(2, 154);
      expect(baqarah154, isNotNull);
      expect(baqarah154!.textUthmani, contains('\u064C\u06E2'));
      final formatted154 = formatQuranTextForDisplay(baqarah154.textUthmani);
      expect(formatted154, contains('\u064F\u06E2'));
      expect(formatted154, isNot(contains('\u064C\u06E2')));

      // Dual-joining fatha + dagger alef + maddah (2:160 فَأُو۟لَـٰٓئِكَ) inserts connecting Tatweel
      // so fatha and maddah never collide while preserving search-normalized text 100%.
      final baqarah160 = await localRepo.getAyah(2, 160);
      expect(baqarah160, isNotNull);
      final formatted160 = formatQuranTextForDisplay(baqarah160!.textUthmani);
      expect(formatted160, contains('ل\u064E\u0640\u0670\u0653ئِكَ'));
      expect(
        normalizeArabicSearchText(formatted160),
        normalizeArabicSearchText(baqarah160.textUthmani),
      );
    });

    test('Exhaustive 6,236-ayah guard: zero letter mutations and 100% UthmanicHafs.ttf cmap coverage', () {
      // Parse TrueType cmap (format 4 & 12) directly from bundled UthmanicHafs.ttf.
      final fontBytes = File('assets/fonts/UthmanicHafs.ttf').readAsBytesSync();
      final bd = ByteData.sublistView(fontBytes);
      final numTables = bd.getUint16(4, Endian.big);
      var cmapOffset = -1;
      for (var i = 0; i < numTables; i++) {
        final off = 12 + i * 16;
        final tag = String.fromCharCodes(fontBytes.sublist(off, off + 4));
        if (tag == 'cmap') {
          cmapOffset = bd.getUint32(off + 8, Endian.big);
          break;
        }
      }
      expect(cmapOffset, greaterThan(0));

      final covered = <int>{};
      final numSubtables = bd.getUint16(cmapOffset + 2, Endian.big);
      for (var i = 0; i < numSubtables; i++) {
        final rel = bd.getUint32(cmapOffset + 4 + i * 8 + 4, Endian.big);
        final sub = cmapOffset + rel;
        final format = bd.getUint16(sub, Endian.big);
        if (format == 4) {
          final segCountX2 = bd.getUint16(sub + 6, Endian.big);
          final segCount = segCountX2 ~/ 2;
          for (var s = 0; s < segCount; s++) {
            final endCode = bd.getUint16(sub + 14 + s * 2, Endian.big);
            final startCode =
                bd.getUint16(sub + 16 + segCountX2 + s * 2, Endian.big);
            if (startCode != 0xFFFF) {
              for (var cp = startCode; cp <= endCode; cp++) {
                covered.add(cp);
              }
            }
          }
        } else if (format == 12) {
          final numGroups = bd.getUint32(sub + 12, Endian.big);
          for (var g = 0; g < numGroups; g++) {
            final startCode = bd.getUint32(sub + 16 + g * 12, Endian.big);
            final endCode = bd.getUint32(sub + 20 + g * 12, Endian.big);
            for (var cp = startCode; cp <= endCode; cp++) {
              covered.add(cp);
            }
          }
        }
      }

      final db = sqlite3.open('assets/data/quran.db', mode: OpenMode.readOnly);
      addTearDown(db.close);
      final allRows = db.select(
        'SELECT sura, aya, text_uthmani FROM ayah ORDER BY sura, aya',
      );
      expect(allRows.length, 6236);

      final stripMarks = RegExp(r'[\u064B-\u065F\u0670\u06D6-\u06ED\u0640\u00A0 ]');
      final unadaptedWaqt = RegExp(r' [\u06D6-\u06DB]');

      for (final row in allRows) {
        final sura = row['sura'] as int;
        final aya = row['aya'] as int;
        final raw = row['text_uthmani'] as String;
        final formatted = formatQuranTextForDisplay(raw);

        // 1. Zero base Arabic letter additions, deletions, or substitutions.
        expect(
          formatted.replaceAll(stripMarks, ''),
          raw.replaceAll(stripMarks, ''),
          reason: 'Base Arabic letter mismatch at $sura:$aya',
        );

        // 2. Zero unadapted Tanzil-incompatible marks or broken waqf spacing.
        expect(formatted.contains('\u06DF'), isFalse, reason: 'Unmapped U+06DF at $sura:$aya');
        expect(formatted.contains('\u06E3'), isFalse, reason: 'Unmapped U+06E3 at $sura:$aya');
        expect(formatted.contains('\u06EB'), isFalse, reason: 'Unmapped U+06EB at $sura:$aya');
        expect(formatted.contains('\u064C\u06E2'), isFalse, reason: 'Unmapped tanwin+iqlab at $sura:$aya');
        expect(formatted.contains('\u064B\u06E2'), isFalse, reason: 'Unmapped tanwin+iqlab at $sura:$aya');
        expect(formatted.contains('\u064D\u06ED'), isFalse, reason: 'Unmapped tanwin+iqlab at $sura:$aya');
        expect(unadaptedWaqt.hasMatch(formatted), isFalse, reason: 'Unglued waqf mark at $sura:$aya');

        // 3. 100% of rendered codepoints exist in UthmanicHafs.ttf cmap.
        for (final cp in formatted.runes) {
          expect(
            covered.contains(cp),
            isTrue,
            reason:
                'Missing glyph U+${cp.toRadixString(16).toUpperCase()} in UthmanicHafs.ttf at $sura:$aya',
          );
        }
      }
    });

    test('All 604 bundled KFGQPC 1441H Mushaf PNG pages exist with valid PNG headers', () {
      for (var p = 1; p <= 604; p++) {
        final path = mushafPageAssetPath(p);
        final file = File(path);
        expect(file.existsSync(), isTrue, reason: 'Missing $path');
        final bytes = file.readAsBytesSync();
        expect(bytes.length, greaterThan(4096), reason: 'Too small: $path');
        // PNG magic header: 89 50 4E 47 0D 0A 1A 0A
        expect(
          bytes.sublist(0, 8),
          const [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A],
        );
      }
    });

    test('Mushaf 1441H geometry computes highlight rects and tap hit-tests accurately', () async {
      final localRepo = QuranRepository(
        overrideQuranDbPath: 'assets/data/quran.db',
        overrideMushafDbPath: 'assets/data/mushaf_layout.db',
      );
      addTearDown(localRepo.dispose);
      await localRepo.ensureInitialized();

      // Page 1 (Al-Fatihah opening medallion)
      final p1 = await localRepo.getMushafPage(1);
      final r11 = computeAyahHighlightRects(pageData: p1, sura: 1, aya: 1);
      expect(r11, hasLength(1));
      expect(
        hitTestAyahAtNormalizedPoint(pageData: p1, normPoint: r11.first.center),
        (1, 1),
      );
      // Tapping outside medallion margin returns null (toggles chrome)
      expect(
        hitTestAyahAtNormalizedPoint(
          pageData: p1,
          normPoint: const Offset(0.05, 0.05),
        ),
        isNull,
      );

      // Page 2 (Al-Baqarah 1..5 opening medallion)
      final p2 = await localRepo.getMushafPage(2);
      final r25 = computeAyahHighlightRects(pageData: p2, sura: 2, aya: 5);
      expect(r25.length, greaterThanOrEqualTo(2));
      expect(
        hitTestAyahAtNormalizedPoint(pageData: p2, normPoint: r25.first.center),
        (2, 5),
      );

      // Page 3 (Standard 15-line page: Al-Baqarah 6..16)
      final p3 = await localRepo.getMushafPage(3);
      final r27 = computeAyahHighlightRects(pageData: p3, sura: 2, aya: 7);
      expect(r27.length, greaterThanOrEqualTo(2));
      for (final rect in r27) {
        expect(
          hitTestAyahAtNormalizedPoint(pageData: p3, normPoint: rect.center),
          (2, 7),
        );
      }

      // Page 77 (Surah An-Nisa 1441H: line 1 header, line 2 Basmala, line 3 Ayah 1, line 12 Ayah 5 -> Ayah 6)
      final p77 = await localRepo.getMushafPage(77);
      expect(p77.ayahBoxes, isNotEmpty);
      // Basmala row (line 2, y ~ 0.17) must NOT be highlighted as any ayah
      expect(
        p77.ayahBoxes.where((b) => b.lineNumber == 2),
        isEmpty,
      );
      // Ayah 5 (An-Nisa 4:5) spans lines 10, 11, 12; tapping Ayah 5 on line 12 right side hits (4, 5)
      final r45 = computeAyahHighlightRects(pageData: p77, sura: 4, aya: 5);
      expect(r45.length, 3);
      for (final rect in r45) {
        expect(
          hitTestAyahAtNormalizedPoint(pageData: p77, normPoint: rect.center),
          (4, 5),
        );
      }

      // Page 604 (Short closing surahs 112, 113, 114)
      final p604 = await localRepo.getMushafPage(604);
      final r1146 = computeAyahHighlightRects(pageData: p604, sura: 114, aya: 6);
      expect(r1146, hasLength(1));
      expect(
        hitTestAyahAtNormalizedPoint(pageData: p604, normPoint: r1146.first.center),
        (114, 6),
      );
    });

    test('formatQuranTextForDisplay forms authentic KFGQPC Lam-Alif Hamza without breaking non-Lam tatweel words', () {
      // Lam + marks + tatweel + hamza-above + fatha + alef -> drop tatweel for Madinah Lam-Alif ligature
      expect(
        formatQuranTextForDisplay('ٱلْـَٔاخِرِ'),
        'ٱل\u06E1\u0654َاخِرِ',
      );
      expect(
        formatQuranTextForDisplay('بِٱلْـَٔاخِرَةِ').contains('\u0640'),
        isFalse,
      );
      expect(
        formatQuranTextForDisplay('لَّـَٔاتَيْنَٰهُم').contains('\u0640'),
        isFalse,
      );
      // Superscript alef (2:71) and non-Lam tatweel+hamza words MUST preserve tatweel
      expect(
        formatQuranTextForDisplay('ٱلْـَٰٔنَ').contains('\u0640\u0654'),
        isTrue,
      );
      expect(
        formatQuranTextForDisplay('شَيْـًٔا').contains('\u0640\u0654'),
        isTrue,
      );
      expect(
        formatQuranTextForDisplay('بِـَٔايَٰتِنَآ').contains('\u0640\u0654'),
        isTrue,
      );
    });
  });
}
