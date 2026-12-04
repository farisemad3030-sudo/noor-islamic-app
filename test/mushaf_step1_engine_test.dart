import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:noor/core/storage/theme_provider.dart';
import 'package:noor/features/quran/mushaf/mushaf_hit_tester.dart';
import 'package:noor/features/quran/mushaf/mushaf_theme.dart';
import 'package:noor/features/quran/quran_repository.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  group('Step 1A: MushafThemeData & MushafPaperThemeNotifier', () {
    test('All 4 semantic paper themes define high-contrast palettes & tint filters', () {
      for (final mode in MushafPaperTheme.values) {
        final theme = MushafThemeData.of(mode);
        expect(theme.mode, mode);

        final bgLum = theme.paperBg.computeLuminance();
        final inkLum = theme.inkColor.computeLuminance();
        final contrast = (bgLum > inkLum)
            ? (bgLum + 0.05) / (inkLum + 0.05)
            : (inkLum + 0.05) / (bgLum + 0.05);

        // WCAG AAA-grade text contrast (> 9:1) across Day, Sepia, Night Emerald & AMOLED.
        expect(
          contrast,
          greaterThan(9.0),
          reason: 'Insufficient calligraphy contrast in $mode: $contrast',
        );
      }

      // Day uses native KFGQPC inks with zero GPU ColorFilter overhead.
      expect(MushafThemeData.day.artworkColorFilter, isNull);
      // Sepia, Night Emerald & AMOLED provide calibrated two-ink ColorFilters.
      expect(MushafThemeData.sepia.artworkColorFilter, isNotNull);
      expect(MushafThemeData.nightEmerald.artworkColorFilter, isNotNull);
      expect(MushafThemeData.amoled.artworkColorFilter, isNotNull);
    });

    test('MushafPaperThemeNotifier cycles all 4 modes and migrates legacy v2 keys', () async {
      SharedPreferences.setMockInitialValues({
        'noor_mushaf_paper_mode_v2': 'dark',
      });
      final prefs = await SharedPreferences.getInstance();
      final container = ProviderContainer(
        overrides: [sharedPreferencesProvider.overrideWithValue(prefs)],
      );
      addTearDown(container.dispose);

      // Migrates legacy 'dark' -> nightEmerald
      expect(
        container.read(mushafPaperThemeProvider),
        MushafPaperTheme.nightEmerald,
      );

      // Cycle: nightEmerald -> amoled -> day -> sepia
      await container
          .read(mushafPaperThemeProvider.notifier)
          .cycleNext(ambientBrightness: Brightness.light);
      expect(container.read(mushafPaperThemeProvider), MushafPaperTheme.amoled);

      await container
          .read(mushafPaperThemeProvider.notifier)
          .cycleNext(ambientBrightness: Brightness.light);
      expect(container.read(mushafPaperThemeProvider), MushafPaperTheme.day);

      await container
          .read(mushafPaperThemeProvider.notifier)
          .cycleNext(ambientBrightness: Brightness.light);
      expect(container.read(mushafPaperThemeProvider), MushafPaperTheme.sepia);
    });
  });

  group('Step 1B: MushafHitTester Two-Pass Normalized Geometry across 604 Pages', () {
    late QuranRepository repo;
    late MushafLayoutMemoryCache layoutCache;

    setUpAll(() async {
      repo = QuranRepository(
        overrideQuranDbPath: 'assets/data/quran.db',
        overrideMushafDbPath: 'assets/data/mushaf_layout.db',
      );
      await repo.ensureInitialized();
      layoutCache = MushafLayoutMemoryCache(maxEntries: 16);
    });

    tearDownAll(() {
      repo.dispose();
    });

    test('Zero overlapping horizontal rects on the same line across all 604 pages & all 6,236 ayahs covered', () async {
      final coveredAyahs = <AyahKey>{};

      for (var p = 1; p <= 604; p++) {
        final pageData = await repo.getMushafPage(p);
        final layout = layoutCache.getOrBuild(pageData);
        expect(layout.segments, isNotEmpty, reason: 'Page $p has 0 segments');

        final byLine = <int, List<AyahLineRect>>{};
        for (final seg in layout.segments) {
          coveredAyahs.add(seg.key);
          expect(seg.minX, greaterThanOrEqualTo(0.0));
          expect(seg.maxX, lessThanOrEqualTo(1.0));
          expect(seg.minY, greaterThanOrEqualTo(0.0));
          expect(seg.maxY, lessThanOrEqualTo(1.0));
          expect(seg.maxX, greaterThan(seg.minX));
          expect(seg.maxY, greaterThan(seg.minY));
          byLine.putIfAbsent(seg.lineNumber, () => <AyahLineRect>[]).add(seg);
        }

        // Verify distinct ayahs on the same line never overlap horizontally.
        for (final entry in byLine.entries) {
          final segs = entry.value;
          for (var i = 0; i < segs.length; i++) {
            for (var j = i + 1; j < segs.length; j++) {
              final a = segs[i];
              final b = segs[j];
              final overlapX =
                  (a.maxX < b.maxX ? a.maxX : b.maxX) -
                  (a.minX > b.minX ? a.minX : b.minX);
              expect(
                overlapX,
                lessThanOrEqualTo(1e-9),
                reason:
                    'Overlapping segments on page $p line ${entry.key}: ${a.key} vs ${b.key}',
              );
            }
          }
        }
      }

      expect(coveredAyahs.length, 6236);
      // Bounded LRU cache strictly respects maxEntries = 16
      expect(layoutCache.peek(604), isNotNull);
      expect(layoutCache.peek(1), isNull);
    });

    test('Pass 2 touch-slop resolves inter-line whitespace taps while rejecting outer margins', () async {
      final pageData = await repo.getMushafPage(10); // Al-Baqarah 62..69
      final layout = MushafPageLayout.fromPageData(pageData);

      final line1Seg =
          layout.segments.firstWhere((s) => s.lineNumber == 1);
      final line2Seg =
          layout.segments.firstWhere((s) => s.lineNumber == 2);

      // Point inside the inter-line gap just below line 1's bottom edge -> resolves to line 1's ayah via Pass 2!
      final gapNearLine1 = Offset(
        (line1Seg.minX + line1Seg.maxX) * 0.5,
        line1Seg.maxY + 0.002,
      );
      expect(line1Seg.contains(gapNearLine1.dx, gapNearLine1.dy), isFalse);
      expect(line2Seg.contains(gapNearLine1.dx, gapNearLine1.dy), isFalse);

      final resolved = MushafHitTester.hitTestNormalized(
        normPoint: gapNearLine1,
        pageSegments: layout.segments,
      );
      expect(resolved, line1Seg.key);

      // Tapping outer top decorative margin returns null so reader toggles chrome.
      expect(
        MushafHitTester.hitTestNormalized(
          normPoint: const Offset(0.5, 0.02),
          pageSegments: layout.segments,
        ),
        isNull,
      );
    });

    test('Inverse Matrix4 zoom (2.2x) + pan + letterboxing resolves exact tapped AyahKey', () async {
      final pageData = await repo.getMushafPage(604); // Surahs 112, 113, 114
      final layout = MushafPageLayout.fromPageData(pageData);

      const viewport = Size(412, 892); // Standard tall Android phone
      const padding = EdgeInsets.symmetric(horizontal: 4, vertical: 2);
      final contentRect = MushafHitTester.computeContentRect(
        viewport,
        pageNumber: 604,
        padding: padding,
      );

      // Target Ayah 112:2 ("ٱللَّهُ ٱلصَّمَدُ")
      const targetKey = AyahKey(112, 2);
      final targetSeg = layout.segmentsFor(targetKey).single;
      final unzoomedCenter = targetSeg.toCanvasRect(contentRect).center;

      // Apply 2.2x zoom + (-140, -210) pan transform
      const scale = 2.2;
      const pan = Offset(-140.0, -210.0);
      final tx = Matrix4.identity()
        ..setEntry(0, 0, scale)
        ..setEntry(1, 1, scale)
        ..setEntry(0, 3, pan.dx)
        ..setEntry(1, 3, pan.dy);

      // Where that ayah appears on screen after zoom + pan:
      final screenTap = Offset(
        unzoomedCenter.dx * scale + pan.dx,
        unzoomedCenter.dy * scale + pan.dy,
      );

      final hit = MushafHitTester.hitTest(
        localTapPosition: screenTap,
        viewportSize: viewport,
        transform: tx,
        pageSegments: layout.segments,
        pageNumber: 604,
        padding: padding,
      );
      expect(hit, targetKey);
    });
  });
}
