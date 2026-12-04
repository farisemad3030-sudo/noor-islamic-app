import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:noor/features/quran/mushaf/mushaf_gesture_arbiter.dart';
import 'package:noor/features/quran/mushaf/mushaf_hit_tester.dart';
import 'package:noor/features/quran/mushaf/mushaf_theme.dart';
import 'package:noor/features/quran/quran_repository.dart';

void main() {
  group('Step 3: MushafGestureArbiter (Swipe vs Pinch vs Focal Double-Tap)', () {
    late QuranRepository repo;
    late MushafPageLayout page1Layout;
    late MushafPageLayout page2Layout;

    setUpAll(() async {
      repo = QuranRepository(
        overrideQuranDbPath: 'assets/data/quran.db',
        overrideMushafDbPath: 'assets/data/mushaf_layout.db',
      );
      await repo.ensureInitialized();
      page1Layout = MushafPageLayout.fromPageData(await repo.getMushafPage(1));
      page2Layout = MushafPageLayout.fromPageData(await repo.getMushafPage(2));
    });

    tearDownAll(() {
      repo.dispose();
    });

    testWidgets(
      '1-finger swipe flips RTL PageView at 1.0x, double-tap zooms to 2.2x locking pager, and single-tap selects Ayah',
      (tester) async {
        final pagerLocked = ValueNotifier<bool>(false);
        addTearDown(pagerLocked.dispose);

        final pageController = PageController();
        addTearDown(pageController.dispose);

        AyahKey? tappedAyah;
        var chromeToggles = 0;

        await tester.pumpWidget(
          MaterialApp(
            home: Directionality(
              textDirection: TextDirection.rtl,
              child: Scaffold(
                body: SizedBox(
                  width: 400,
                  height: 800,
                  child: ValueListenableBuilder<bool>(
                    valueListenable: pagerLocked,
                    builder: (context, locked, _) {
                      return PageView.builder(
                        controller: pageController,
                        itemCount: 2,
                        physics: locked
                            ? const NeverScrollableScrollPhysics()
                            : const SmoothMushafPagePhysics(
                                parent: ClampingScrollPhysics(),
                              ),
                        itemBuilder: (context, idx) {
                          final layout = idx == 0 ? page1Layout : page2Layout;
                          return MushafGestureArbiter(
                            pageNumber: idx + 1,
                            layout: layout,
                            theme: MushafThemeData.day,
                            externalZoomScale: 1.0,
                            onPagerLockChanged: (l) => pagerLocked.value = l,
                            onExternalZoomReset: () {},
                            onAyahTapped: (k) => tappedAyah = k,
                            onToggleChrome: () => chromeToggles++,
                            child: ColoredBox(
                              color: Colors.white,
                              child: Center(child: Text('P${idx + 1}')),
                            ),
                          );
                        },
                      );
                    },
                  ),
                ),
              ),
            ),
          ),
        );

        expect(find.text('P1'), findsOneWidget);
        expect(pagerLocked.value, isFalse);

        // 1. At 1.0x zoom, 1-finger horizontal fling flips smoothly to Page 2 in RTL
        await tester.fling(find.byType(PageView), const Offset(300, 0), 1200);
        await tester.pumpAndSettle();
        expect(find.text('P2'), findsOneWidget);

        // Fling back to Page 1
        await tester.fling(find.byType(PageView), const Offset(-300, 0), 1200);
        await tester.pumpAndSettle();
        expect(find.text('P1'), findsOneWidget);

        // 2. Single tap at center of Page 1 selects Al-Fatihah Ayah 5
        await tester.tapAt(const Offset(200, 400));
        await tester.pumpAndSettle();
        expect(tappedAyah, isNotNull);
        expect(tappedAyah!.surah, 1);

        // 3. Single tap on outer top margin toggles chrome instead of selecting Ayah
        tappedAyah = null;
        await tester.tapAt(const Offset(200, 20));
        await tester.pumpAndSettle();
        expect(tappedAyah, isNull);
        expect(chromeToggles, 1);

        // 4. Focal double-tap animates zoom to 2.2x AND locks PageView swipe!
        await tester.tapAt(const Offset(200, 400));
        await tester.pump(const Duration(milliseconds: 50));
        await tester.tapAt(const Offset(200, 400));
        await tester.pumpAndSettle();

        expect(pagerLocked.value, isTrue);
        expect(find.textContaining('٢٢٠٪'), findsOneWidget);

        // While zoomed in at 2.2x, horizontal drag pans the page and does NOT flip to Page 2!
        await tester.drag(find.byType(PageView), const Offset(220, 0));
        await tester.pumpAndSettle();
        expect(find.text('P1'), findsOneWidget);

        // 5. Double-tapping again zooms smoothly back to 1.0x and unlocks PageView!
        await tester.tapAt(const Offset(200, 400));
        await tester.pump(const Duration(milliseconds: 50));
        await tester.tapAt(const Offset(200, 400));
        await tester.pumpAndSettle();

        expect(pagerLocked.value, isFalse);
      },
    );
  });
}
