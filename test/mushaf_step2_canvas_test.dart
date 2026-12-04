import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:noor/features/quran/mushaf/mushaf_highlight_painter.dart';
import 'package:noor/features/quran/mushaf/mushaf_hit_tester.dart';
import 'package:noor/features/quran/mushaf/mushaf_page_canvas.dart';
import 'package:noor/features/quran/mushaf/mushaf_theme.dart';
import 'package:noor/features/quran/mushaf/mushaf_themed_page_image.dart';
import 'package:noor/features/quran/quran_models.dart';
import 'package:noor/features/quran/quran_repository.dart';

void main() {
  group('Step 2: 4-Layer MushafPageCanvas & Seamless Path.union Highlight', () {
    test('Multi-line Ayah segments merge via PathOperation.union into a single continuous contour', () async {
      final repo = QuranRepository(
        overrideQuranDbPath: 'assets/data/quran.db',
        overrideMushafDbPath: 'assets/data/mushaf_layout.db',
      );
      addTearDown(repo.dispose);
      await repo.ensureInitialized();

      final page10Layout =
          MushafPageLayout.fromPageData(await repo.getMushafPage(10));
      final segs = page10Layout.segmentsFor(const AyahKey(2, 64));
      expect(segs.length, 3);

      const contentRect = Rect.fromLTWH(0, 0, 756, 1241);
      final unified = MushafHighlightPainter.buildUnifiedAyahPath(
        segments: segs,
        contentRect: contentRect,
      );
      expect(unified, isNotNull);

      final metrics = unified!.computeMetrics().toList();
      expect(metrics.length, 1);

      for (final s in segs) {
        expect(unified.contains(s.toCanvasRect(contentRect).center), isTrue);
      }
    });

    testWidgets('MushafPageCanvas isolates Layer 1 highlight repaints without rebuilding Layer 3 ink Image', (tester) async {
      final page1Layout = MushafPageLayout(
        pageNumber: 1,
        aspectRatio: 583.0 / 800.0,
        segments: const <AyahLineRect>[
          AyahLineRect(
            surah: 1,
            ayah: 2,
            lineNumber: 3,
            minX: 0.212,
            minY: 0.343,
            maxX: 0.788,
            maxY: 0.401,
          ),
          AyahLineRect(
            surah: 1,
            ayah: 4,
            lineNumber: 4,
            minX: 0.144,
            minY: 0.409,
            maxX: 0.500,
            maxY: 0.469,
          ),
          AyahLineRect(
            surah: 1,
            ayah: 7,
            lineNumber: 7,
            minX: 0.220,
            minY: 0.609,
            maxX: 0.780,
            maxY: 0.669,
          ),
        ],
        segmentsByAyah: <AyahKey, List<AyahLineRect>>{
          const AyahKey(1, 2): const <AyahLineRect>[
            AyahLineRect(
              surah: 1,
              ayah: 2,
              lineNumber: 3,
              minX: 0.212,
              minY: 0.343,
              maxX: 0.788,
              maxY: 0.401,
            ),
          ],
          const AyahKey(1, 4): const <AyahLineRect>[
            AyahLineRect(
              surah: 1,
              ayah: 4,
              lineNumber: 4,
              minX: 0.144,
              minY: 0.409,
              maxX: 0.500,
              maxY: 0.469,
            ),
          ],
          const AyahKey(1, 7): const <AyahLineRect>[
            AyahLineRect(
              surah: 1,
              ayah: 7,
              lineNumber: 7,
              minX: 0.220,
              minY: 0.609,
              maxX: 0.780,
              maxY: 0.669,
            ),
          ],
        },
        ayahsByKey: const <AyahKey, AyahItem>{},
      );

      final highlightNotifier = ValueNotifier<HighlightOverlayState>(
        HighlightOverlayState.empty,
      );
      addTearDown(highlightNotifier.dispose);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SizedBox(
              width: 400,
              height: 800,
              child: MushafPageCanvas(
                pageNumber: 1,
                layout: page1Layout,
                theme: MushafThemeData.day,
                highlightListenable: highlightNotifier,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(MushafPageCanvas), findsOneWidget);
      expect(find.byType(Image), findsOneWidget);
      expect(
        find.descendant(
          of: find.byType(MushafPageCanvas),
          matching: find.byType(ColorFiltered),
        ),
        findsNothing,
      );

      final imageElementBefore = tester.element(find.byType(Image));

      highlightNotifier.value = HighlightOverlayState(
        activeAudioAyah: const AyahKey(1, 2),
        userSelectedAyah: const AyahKey(1, 4),
        bookmarkedAyahs: {const AyahKey(1, 7)},
      );
      await tester.pumpAndSettle();

      final imageElementAfter = tester.element(find.byType(Image));
      expect(identical(imageElementBefore, imageElementAfter), isTrue);
    });

    test('MushafPngRecolorer decodes indexed PNG to exact premultiplied RGBA8888 bypassing Android ImageDecoder', () {
      final raw = File('assets/mushaf/p004.png').readAsBytesSync();

      // 1. Night Emerald decode: ink -> warm ivory (243,239,228), ornament -> emerald (26,84,61)
      final night = MushafPngRecolorer.decodeIndexedPngToPremulRgba(
        raw,
        targetInkArgb: MushafThemeData.nightEmerald.artworkTargetInk!.toARGB32(),
        targetOrnamentArgb:
            MushafThemeData.nightEmerald.artworkTargetOrnament!.toARGB32(),
      );
      expect(night.width, 756);
      expect(night.height, 1241);
      expect(night.rgba.length, 756 * 1241 * 4);

      var foundIvoryInk = false;
      var foundEmeraldOrnament = false;
      var foundTransparent = false;
      for (var i = 0; i < night.rgba.length; i += 4) {
        final r = night.rgba[i];
        final g = night.rgba[i + 1];
        final b = night.rgba[i + 2];
        final a = night.rgba[i + 3];
        if (a == 0) {
          expect(r | g | b, 0);
          foundTransparent = true;
        } else if (a == 251 && r == 239 && g == 235 && b == 224) {
          // Premultiplied (243,239,228) * 251/255 = (239,235,224)
          foundIvoryInk = true;
        } else if (a == 254 && r == 26 && g == 84 && b == 61) {
          foundEmeraldOrnament = true;
        }
        if (foundIvoryInk && foundEmeraldOrnament && foundTransparent) break;
      }
      expect(foundTransparent, isTrue);
      expect(foundIvoryInk, isTrue);
      expect(foundEmeraldOrnament, isTrue);

      // 2. Day decode (null targets): native KFGQPC sage green (191,232,193) preserved
      final day = MushafPngRecolorer.decodeIndexedPngToPremulRgba(raw);
      expect(day.width, 756);
      expect(day.height, 1241);
      var foundSageBorder = false;
      for (var i = 0; i < day.rgba.length; i += 4) {
        if (day.rgba[i + 3] == 254 &&
            day.rgba[i] == 190 &&
            day.rgba[i + 1] == 231 &&
            day.rgba[i + 2] == 192) {
          foundSageBorder = true;
          break;
        }
      }
      expect(foundSageBorder, isTrue);
    });

    testWidgets('MushafPageCanvas in nightEmerald uses CPU-recolored MushafThemedPageImage with zero ColorFiltered', (tester) async {
      final highlightNotifier = ValueNotifier<HighlightOverlayState>(
        HighlightOverlayState.empty,
      );
      addTearDown(highlightNotifier.dispose);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SizedBox(
              width: 400,
              height: 800,
              child: MushafPageCanvas(
                pageNumber: 4,
                layout: null,
                theme: MushafThemeData.nightEmerald,
                highlightListenable: highlightNotifier,
              ),
            ),
          ),
        ),
      );

      expect(
        find.descendant(
          of: find.byType(MushafPageCanvas),
          matching: find.byType(ColorFiltered),
        ),
        findsNothing,
      );
      final img = tester.widget<Image>(find.byType(Image));
      expect(img.image, isA<MushafThemedPageImage>());
    });

    test('MushafThemedPageImage resolves end-to-end ImageStream to a real 756x1241 ui.Image', () async {
      TestWidgetsFlutterBinding.ensureInitialized();
      PaintingBinding.instance.imageCache.clear();
      final provider = MushafPageCanvas.imageProviderFor(
        7,
        MushafThemeData.nightEmerald,
      );
      final completer = Completer<ImageInfo>();
      final stream = provider.resolve(ImageConfiguration.empty);
      late ImageStreamListener listener;
      listener = ImageStreamListener(
        (info, _) {
          stream.removeListener(listener);
          if (!completer.isCompleted) completer.complete(info);
        },
        onError: (err, st) {
          stream.removeListener(listener);
          if (!completer.isCompleted) completer.completeError(err, st);
        },
      );
      stream.addListener(listener);
      final info = await completer.future.timeout(const Duration(seconds: 10));
      expect(info.image.width, 756);
      expect(info.image.height, 1241);
      info.dispose();
    });
  });
}
