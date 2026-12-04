import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../features/audio/full_player_screen.dart';
import '../features/audio/reciter_detail_screen.dart';
import '../features/audio/reciters_screen.dart';
import '../features/azkar/azkar_screen.dart';
import '../features/azkar/zikr_reader_screen.dart';
import '../features/extras/names_of_allah_screen.dart';
import '../features/extras/prayer_tracker_screen.dart';
import '../features/extras/qibla_screen.dart';
import '../features/extras/reminders_settings_screen.dart';
import '../features/extras/sources_screen.dart';
import '../features/extras/tasbeeh_screen.dart';
import '../features/extras/widgets_settings_screen.dart';
import '../features/home/home_screen.dart';
import '../features/more/more_screen.dart';
import '../features/prayer/prayer_settings_screen.dart';
import '../features/prayer/prayer_times_screen.dart';
import '../features/prayer/reminder_check_screen.dart';
import '../features/quran/bookmarks_screen.dart';
import '../features/quran/quran_models.dart';
import '../features/quran/quran_reader_screen.dart';
import '../features/quran/quran_screen.dart';
import '../features/quran/search_screen.dart';
import 'widgets/app_shell.dart';

abstract final class AppRoutes {
  static const home = '/home';
  static const quran = '/quran';
  static const quranRead = '/quran/read';
  static const quranSearch = '/quran/search';
  static const quranBookmarks = '/quran/bookmarks';
  static const audioReciters = '/audio/reciters';
  static const audioPlayer = '/audio/player';
  static const azkar = '/azkar';
  static const more = '/more';
  static const prayerTimes = '/prayer-times';
  static const prayerSettings = '/prayer-settings';
  static const reminderCheck = '/reminder-check';
  static const qibla = '/extras/qibla';
  static const tasbeeh = '/extras/tasbeeh';
  static const namesOfAllah = '/extras/names';
  static const prayerTracker = '/extras/tracker';
  static const remindersSettings = '/extras/reminders';
  static const widgetsSettings = '/extras/widgets';
  static const sources = '/extras/sources';
}

/// Snappy, interruptible, RTL-aware page transition honoring Android's
/// reduced-motion accessibility setting (`MediaQuery.disableAnimationsOf`).
/// Uses pure lightweight fade for heavy calligraphy views ([fadeOnly]) so
/// opening and closing the Mushaf stays 60/120fps with zero stutter.
CustomTransitionPage<void> _noorPage(
  GoRouterState state,
  Widget child, {
  bool modalLift = false,
  bool fadeOnly = false,
}) {
  return CustomTransitionPage<void>(
    key: state.pageKey,
    child: child,
    transitionDuration: Duration(milliseconds: fadeOnly ? 170 : 200),
    reverseTransitionDuration: Duration(milliseconds: fadeOnly ? 140 : 160),
    transitionsBuilder: (context, animation, secondaryAnimation, child) {
      if (MediaQuery.disableAnimationsOf(context)) {
        return child;
      }
      final curved = CurvedAnimation(
        parent: animation,
        curve: Curves.easeOutCubic,
        reverseCurve: Curves.easeInCubic,
      );
      if (fadeOnly) {
        return FadeTransition(opacity: curved, child: child);
      }
      final beginOffset = modalLift
          ? const Offset(0.0, 0.06)
          : const Offset(-0.04, 0.0); // Subtle RTL slide from left
      return FadeTransition(
        opacity: curved,
        child: SlideTransition(
          position: Tween<Offset>(
            begin: beginOffset,
            end: Offset.zero,
          ).animate(curved),
          child: child,
        ),
      );
    },
  );
}

/// Uses Flutter's official [IndexedStack] (only the 1 active tab is ever painted
/// or hit-tested — zero z-order overlap and zero frozen offstage layers) wrapped
/// with a lightweight 150ms fade-in on tab switch.
class _AnimatedBranchContainer extends StatelessWidget {
  const _AnimatedBranchContainer({
    required this.currentIndex,
    required this.children,
  });

  final int currentIndex;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final stack = IndexedStack(
      index: currentIndex,
      children: children,
    );
    if (MediaQuery.disableAnimationsOf(context)) {
      return stack;
    }
    return TweenAnimationBuilder<double>(
      key: ValueKey<int>(currentIndex),
      tween: Tween<double>(begin: 0.72, end: 1.0),
      duration: const Duration(milliseconds: 150),
      curve: Curves.easeOutCubic,
      builder: (context, opacity, child) => Opacity(
        opacity: opacity,
        child: child,
      ),
      child: stack,
    );
  }
}

final rootNavigatorKey = GlobalKey<NavigatorState>(debugLabel: 'noor_root_nav');

final routerProvider = Provider<GoRouter>((ref) {
  return GoRouter(
    navigatorKey: rootNavigatorKey,
    initialLocation: AppRoutes.home,
    routes: [
      StatefulShellRoute(
        builder: (context, state, navigationShell) {
          return AppShell(navigationShell: navigationShell);
        },
        navigatorContainerBuilder: (context, navigationShell, children) {
          return _AnimatedBranchContainer(
            currentIndex: navigationShell.currentIndex,
            children: children,
          );
        },
        branches: [
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: AppRoutes.home,
                builder: (context, state) => const HomeScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: AppRoutes.quran,
                builder: (context, state) => const QuranScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: AppRoutes.azkar,
                builder: (context, state) => const AzkarScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: AppRoutes.more,
                builder: (context, state) => const MoreScreen(),
              ),
            ],
          ),
        ],
      ),
      GoRoute(
        path: AppRoutes.prayerTimes,
        pageBuilder: (context, state) =>
            _noorPage(state, const PrayerTimesScreen()),
      ),
      GoRoute(
        path: AppRoutes.prayerSettings,
        pageBuilder: (context, state) =>
            _noorPage(state, const PrayerSettingsScreen()),
      ),
      GoRoute(
        path: AppRoutes.reminderCheck,
        pageBuilder: (context, state) =>
            _noorPage(state, const ReminderCheckScreen()),
      ),
      GoRoute(
        path: AppRoutes.quranRead,
        pageBuilder: (context, state) {
          final qp = state.uri.queryParameters;
          final mode = QuranReadingMode.fromKey(qp['mode']);
          final sura = int.tryParse(qp['sura'] ?? '') ?? 1;
          final aya = int.tryParse(qp['aya'] ?? '') ?? 1;
          final page = int.tryParse(qp['page'] ?? '') ?? 1;
          return _noorPage(
            state,
            QuranReaderScreen(
              initialMode: mode,
              initialSura: sura,
              initialAya: aya,
              initialPage: page,
            ),
            fadeOnly: true,
          );
        },
      ),
      GoRoute(
        path: AppRoutes.quranSearch,
        pageBuilder: (context, state) =>
            _noorPage(state, const QuranSearchScreen()),
      ),
      GoRoute(
        path: AppRoutes.quranBookmarks,
        pageBuilder: (context, state) =>
            _noorPage(state, const QuranBookmarksScreen()),
      ),
      GoRoute(
        path: AppRoutes.audioReciters,
        pageBuilder: (context, state) =>
            _noorPage(state, const RecitersScreen()),
      ),
      GoRoute(
        path: '/audio/reciter/:reciterId',
        pageBuilder: (context, state) {
          final id = int.tryParse(state.pathParameters['reciterId'] ?? '') ?? 1;
          return _noorPage(state, ReciterDetailScreen(reciterId: id));
        },
      ),
      GoRoute(
        path: AppRoutes.audioPlayer,
        pageBuilder: (context, state) =>
            _noorPage(state, const FullPlayerScreen(), modalLift: true),
      ),
      GoRoute(
        path: '/azkar/favorites',
        pageBuilder: (context, state) =>
            _noorPage(state, const ZikrReaderScreen(categoryId: 'favorites')),
      ),
      GoRoute(
        path: '/azkar/category/:categoryId',
        pageBuilder: (context, state) {
          final categoryId = state.pathParameters['categoryId'] ?? 'cat_1';
          return _noorPage(state, ZikrReaderScreen(categoryId: categoryId));
        },
      ),
      GoRoute(
        path: AppRoutes.qibla,
        pageBuilder: (context, state) => _noorPage(state, const QiblaScreen()),
      ),
      GoRoute(
        path: AppRoutes.tasbeeh,
        pageBuilder: (context, state) =>
            _noorPage(state, const TasbeehScreen()),
      ),
      GoRoute(
        path: AppRoutes.namesOfAllah,
        pageBuilder: (context, state) =>
            _noorPage(state, const NamesOfAllahScreen()),
      ),
      GoRoute(
        path: AppRoutes.prayerTracker,
        pageBuilder: (context, state) =>
            _noorPage(state, const PrayerTrackerScreen()),
      ),
      GoRoute(
        path: AppRoutes.remindersSettings,
        pageBuilder: (context, state) =>
            _noorPage(state, const RemindersSettingsScreen()),
      ),
      GoRoute(
        path: AppRoutes.widgetsSettings,
        pageBuilder: (context, state) =>
            _noorPage(state, const WidgetsSettingsScreen()),
      ),
      GoRoute(
        path: AppRoutes.sources,
        pageBuilder: (context, state) =>
            _noorPage(state, const SourcesScreen()),
      ),
    ],
  );
});
