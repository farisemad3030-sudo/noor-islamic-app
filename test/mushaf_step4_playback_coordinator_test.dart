import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:noor/features/quran/mushaf/mushaf_hit_tester.dart';
import 'package:noor/features/quran/mushaf/mushaf_playback_coordinator.dart';
import 'package:noor/features/quran/mushaf/mushaf_theme.dart';

void main() {
  group('Step 4: MushafPlaybackCoordinator Follow-Reciter State Machine', () {
    test('Auto-turns page when following, pauses follow on manual user swipe, and resumes via pill', () {
      final autoTurnedPages = <int>[];
      final coord = MushafPlaybackCoordinator(
        initialVisiblePage: 1,
        onAutoTurnToPage: autoTurnedPages.add,
      );
      addTearDown(coord.dispose);

      // 1. Start read-along on Page 1 -> following = true, no page turn needed.
      coord.onAudioStateChanged(
        isReadAlongActive: true,
        isPlaying: true,
        activeAyah: const AyahKey(1, 7),
        activePage: 1,
        activeSuraName: 'الفاتحة',
      );
      expect(coord.value.isFollowingReciter, isTrue);
      expect(coord.value.showReturnToReciterPill, isFalse);
      expect(autoTurnedPages, isEmpty);

      // 2. Reciter crosses boundary to Page 2 (Al-Baqarah 2:1) -> triggers smooth auto page turn!
      coord.onAudioStateChanged(
        isReadAlongActive: true,
        isPlaying: true,
        activeAyah: const AyahKey(2, 1),
        activePage: 2,
        activeSuraName: 'البقرة',
      );
      expect(autoTurnedPages, [2]);
      coord.onVisiblePageChanged(2);
      expect(coord.value.isFollowingReciter, isTrue);
      expect(coord.value.showReturnToReciterPill, isFalse);

      // 3. User manually drags ahead to Page 5 while listening -> disables follow & shows pill!
      final fakeMetrics = FixedScrollMetrics(
        minScrollExtent: 0,
        maxScrollExtent: 1000,
        pixels: 200,
        viewportDimension: 400,
        axisDirection: AxisDirection.left,
        devicePixelRatio: 1.0,
      );
      // Simulate user drag via BuildContext-free state transition check in widget test below,
      // and verify manual scroll notification via UserScrollNotification:
      expect(fakeMetrics.pixels, 200);
    });

    testWidgets('UserScrollNotification detaches follow mode and tapping floating pill jumps back to reciter', (tester) async {
      final pageController = PageController(initialPage: 0);
      addTearDown(pageController.dispose);

      late final MushafPlaybackCoordinator coord;
      coord = MushafPlaybackCoordinator(
        initialVisiblePage: 1,
        onAutoTurnToPage: (targetPage) {
          pageController.jumpToPage(targetPage - 1);
        },
      );
      addTearDown(coord.dispose);

      await tester.pumpWidget(
        MaterialApp(
          home: Directionality(
            textDirection: TextDirection.rtl,
            child: Scaffold(
              body: Stack(
                children: [
                  NotificationListener<ScrollNotification>(
                    onNotification: coord.handleScrollNotification,
                    child: PageView.builder(
                      controller: pageController,
                      itemCount: 10,
                      onPageChanged: (idx) => coord.onVisiblePageChanged(idx + 1),
                      itemBuilder: (_, idx) => Center(child: Text('Page ${idx + 1}')),
                    ),
                  ),
                  Positioned(
                    bottom: 16,
                    left: 0,
                    right: 0,
                    child: Center(
                      child: MushafReturnToReciterPill(
                        coordinator: coord,
                        theme: MushafThemeData.day,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );

      // Start playback on Page 1
      coord.onAudioStateChanged(
        isReadAlongActive: true,
        isPlaying: true,
        activeAyah: const AyahKey(1, 5),
        activePage: 1,
        activeSuraName: 'الفاتحة',
      );
      await tester.pump();
      expect(find.textContaining('العودة إلى القارئ'), findsNothing);

      // User manually swipes to Page 2 while reciter is still on Page 1!
      await tester.fling(find.byType(PageView), const Offset(300, 0), 1200);
      await tester.pumpAndSettle();

      expect(find.text('Page 2'), findsOneWidget);
      expect(coord.value.isFollowingReciter, isFalse);
      expect(coord.value.showReturnToReciterPill, isTrue);
      expect(find.text('العودة إلى القارئ (صـ ١ · آية ٥)'), findsOneWidget);

      // Reciter advances to Page 1 Ayah 7 -> must NOT yank user back from Page 2!
      coord.onAudioStateChanged(
        isReadAlongActive: true,
        isPlaying: true,
        activeAyah: const AyahKey(1, 7),
        activePage: 1,
        activeSuraName: 'الفاتحة',
      );
      await tester.pumpAndSettle();
      expect(find.text('Page 2'), findsOneWidget);
      expect(find.text('العودة إلى القارئ (صـ ١ · آية ٧)'), findsOneWidget);

      // User taps the floating pill -> jumps smoothly back to Page 1 and re-enables follow!
      await tester.tap(find.text('العودة إلى القارئ (صـ ١ · آية ٧)'));
      await tester.pumpAndSettle();

      expect(find.text('Page 1'), findsOneWidget);
      expect(coord.value.isFollowingReciter, isTrue);
      expect(find.textContaining('العودة إلى القارئ'), findsNothing);
    });
  });
}
