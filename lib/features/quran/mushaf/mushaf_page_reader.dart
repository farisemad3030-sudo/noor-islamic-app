import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_colors.dart';
import '../../audio/audio_models.dart';
import '../../audio/audio_providers.dart';
import '../../audio/read_along_controls.dart';
import '../quran_models.dart';
import '../quran_providers.dart';
import 'mushaf_bottom_sheet.dart';
import 'mushaf_gesture_arbiter.dart';
import 'mushaf_highlight_painter.dart';
import 'mushaf_hit_tester.dart';
import 'mushaf_page_canvas.dart';
import 'mushaf_playback_coordinator.dart';
import 'mushaf_theme.dart';

/// Clean, modular 604-page 15-line KFGQPC 1441H Madinah Mushaf Reader
/// re-architected directly from `quran_app_architecture_guide.md`:
///
/// 1. **4-Layer Compositing Stack** ([MushafPageCanvas] + [MushafThemeData] across Day, Sepia, Night Emerald & AMOLED)
/// 2. **Seamless `PathOperation.union` Multi-Line Highlight** ([MushafHighlightPainter] isolated on Layer 1)
/// 3. **Two-Pass Normalized Hit-Testing with Touch-Slop** ([MushafHitTester] + [MushafLayoutMemoryCache])
/// 4. **Conflict-Free Pinch / Focal Double-Tap Zoom vs. RTL Swipe** ([MushafGestureArbiter])
/// 5. **Follow-Reciter Audio State Machine & Return Pill** ([MushafPlaybackCoordinator])
/// 6. **3-Snap Contextual Action & Tafsir Bottom Sheet** ([showMushafAyahBottomSheet])
class MushafPageReader extends ConsumerStatefulWidget {
  const MushafPageReader({
    super.key,
    required this.initialPage,
    this.initialHighlightedSura,
    this.initialHighlightedAya,
    required this.onSwitchToVerseList,
  });

  final int initialPage;
  final int? initialHighlightedSura;
  final int? initialHighlightedAya;
  final void Function(int sura, int aya) onSwitchToVerseList;

  @override
  ConsumerState<MushafPageReader> createState() => _MushafPageReaderState();
}

class _MushafPageReaderState extends ConsumerState<MushafPageReader> {
  late final PageController _pageController = PageController(
    initialPage: widget.initialPage.clamp(1, 604) - 1,
  );
  late final ValueNotifier<int> _currentPageNotifier = ValueNotifier<int>(
    widget.initialPage.clamp(1, 604),
  );
  late final ValueNotifier<AyahKey?> _selectedAyahNotifier =
      ValueNotifier<AyahKey?>(
    widget.initialHighlightedSura != null &&
            widget.initialHighlightedAya != null
        ? AyahKey(
            widget.initialHighlightedSura!,
            widget.initialHighlightedAya!,
          )
        : null,
  );
  final ValueNotifier<bool> _chromeVisibleNotifier = ValueNotifier<bool>(true);
  final ValueNotifier<bool> _pagerLockedNotifier = ValueNotifier<bool>(false);
  final MushafLayoutMemoryCache _layoutMemoryCache = MushafLayoutMemoryCache();

  late final MushafPlaybackCoordinator _playbackCoordinator =
      MushafPlaybackCoordinator(
    initialVisiblePage: widget.initialPage.clamp(1, 604),
    onAutoTurnToPage: _animateToPageSmoothly,
  );

  Timer? _savePageDebounce;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final page = _currentPageNotifier.value;
      ref.read(quranRepositoryProvider).prefetchNeighborPages(page);
      _prewarmPageWindow(page);
    });
  }

  @override
  void dispose() {
    _savePageDebounce?.cancel();
    _playbackCoordinator.dispose();
    _pageController.dispose();
    _currentPageNotifier.dispose();
    _selectedAyahNotifier.dispose();
    _chromeVisibleNotifier.dispose();
    _pagerLockedNotifier.dispose();
    super.dispose();
  }

  /// Sliding-window `[P-2 .. P+2]` GPU texture pre-warmer (Architecture Guide §1.4.2).
  void _prewarmPageWindow(int centerPage, [MushafThemeData? theme]) {
    if (!mounted) return;
    final activeTheme = theme ?? _readTheme(context);
    for (final delta in const [0, 1, -1, 2, -2]) {
      final p = centerPage + delta;
      if (p < 1 || p > 604) continue;
      unawaited(
        precacheImage(MushafPageCanvas.imageProviderFor(p, activeTheme), context)
            .catchError((_) {}),
      );
    }
  }

  MushafThemeData _readTheme(BuildContext context) {
    final paperThemeOverride = ref.read(mushafPaperThemeProvider);
    final legacyNightOverride = ref.read(mushafNightModeProvider);
    final ambient = Theme.of(context).brightness;
    if (paperThemeOverride != null) {
      return MushafThemeData.of(paperThemeOverride);
    }
    if (legacyNightOverride != null) {
      return legacyNightOverride
          ? MushafThemeData.nightEmerald
          : MushafThemeData.day;
    }
    return MushafThemeData.resolve(
      overrideMode: null,
      ambientBrightness: ambient,
    );
  }

  void _jumpToPage(int page) {
    final safe = page.clamp(1, 604);
    if (_pageController.hasClients) {
      _pageController.jumpToPage(safe - 1);
    }
    _currentPageNotifier.value = safe;
    _pagerLockedNotifier.value = false;
    _playbackCoordinator.onVisiblePageChanged(safe);
  }

  void _animateToPageSmoothly(int page) {
    final safe = page.clamp(1, 604);
    if (_pageController.hasClients) {
      unawaited(
        _pageController.animateToPage(
          safe - 1,
          duration: const Duration(milliseconds: 350),
          curve: Curves.easeOutCubic,
        ),
      );
    } else {
      _currentPageNotifier.value = safe;
    }
  }

  void _onPageChanged(int index) {
    final nextPage = (index + 1).clamp(1, 604);
    _currentPageNotifier.value = nextPage;
    _playbackCoordinator.onVisiblePageChanged(nextPage);

    if (_pagerLockedNotifier.value) {
      _pagerLockedNotifier.value = false;
    }

    ref.read(quranRepositoryProvider).prefetchNeighborPages(nextPage);
    _prewarmPageWindow(nextPage);

    _savePageDebounce?.cancel();
    _savePageDebounce = Timer(const Duration(milliseconds: 450), () {
      unawaited(_savePageLastRead(nextPage));
    });
  }

  Future<void> _savePageLastRead(int page) async {
    final pageData = await ref.read(quranRepositoryProvider).getMushafPage(page);
    if (!mounted || pageData.ayahs.isEmpty) return;
    final first = pageData.ayahs.first;
    await ref.read(lastReadProvider.notifier).savePosition(
          sura: first.sura,
          aya: first.aya,
          page: page,
          mode: QuranReadingMode.mushaf,
          suraName: first.suraName,
        );
  }

  MushafThemeData _resolveTheme(BuildContext context) {
    final paperThemeOverride = ref.watch(mushafPaperThemeProvider);
    final legacyNightOverride = ref.watch(mushafNightModeProvider);
    final ambient = Theme.of(context).brightness;

    if (paperThemeOverride != null) {
      return MushafThemeData.of(paperThemeOverride);
    }
    if (legacyNightOverride != null) {
      return legacyNightOverride
          ? MushafThemeData.nightEmerald
          : MushafThemeData.day;
    }
    return MushafThemeData.resolve(
      overrideMode: null,
      ambientBrightness: ambient,
    );
  }

  @override
  Widget build(BuildContext context) {
    final mushafTheme = _resolveTheme(context);
    final externalZoom = ref.watch(mushafZoomProvider);
    final reducedMotion = MediaQuery.disableAnimationsOf(context);

    // Subscribe ONLY to semantic verse/page audio transitions (never 5–20 Hz clock ticks!).
    ref.listen<(AudioPlaybackMode?, bool, int?, int?, int?, String)>(
      audioSnapshotProvider.select((async) {
        final s = async.asData?.value;
        return (
          s?.mode,
          s?.isPlaying ?? false,
          s?.activeSura,
          s?.activeAya,
          s?.activePage,
          s?.activeSuraName ?? '',
        );
      }),
      (prev, next) {
        final (mode, isPlaying, sura, aya, activePage, suraName) = next;
        final isReadAlong = mode == AudioPlaybackMode.ayahReadAlong;
        _playbackCoordinator.onAudioStateChanged(
          isReadAlongActive: isReadAlong,
          isPlaying: isPlaying,
          activeAyah: (isReadAlong && sura != null && aya != null)
              ? AyahKey(sura, aya)
              : null,
          activePage: isReadAlong ? activePage : null,
          activeSuraName: suraName,
        );
      },
    );

    return ValueListenableBuilder<bool>(
      valueListenable: _chromeVisibleNotifier,
      builder: (context, chromeVisible, readerBody) {
        return Scaffold(
          backgroundColor: mushafTheme.paperBg,
          appBar: chromeVisible
              ? _MushafTopAppBar(
                  currentPageNotifier: _currentPageNotifier,
                  selectedAyahNotifier: _selectedAyahNotifier,
                  theme: mushafTheme,
                  zoomScale: externalZoom,
                  onSwitchToVerseList: widget.onSwitchToVerseList,
                )
              : null,
          body: SafeArea(
            top: !chromeVisible,
            bottom: !chromeVisible,
            child: readerBody!,
          ),
          bottomNavigationBar: chromeVisible
              ? _MushafBottomBar(
                  currentPageNotifier: _currentPageNotifier,
                  theme: mushafTheme,
                  onJumpToPage: _jumpToPage,
                  onStepPage: _animateToPageSmoothly,
                )
              : null,
        );
      },
      child: Directionality(
        textDirection: TextDirection.rtl,
        child: Stack(
          fit: StackFit.expand,
          children: [
            NotificationListener<ScrollNotification>(
              onNotification: _playbackCoordinator.handleScrollNotification,
              child: ValueListenableBuilder<bool>(
                valueListenable: _pagerLockedNotifier,
                builder: (context, pagerLocked, _) {
                  final lockSwipe = pagerLocked ||
                      externalZoom > MushafGestureArbiter.zoomLockThreshold;
                  return PageView.builder(
                    controller: _pageController,
                    itemCount: 604,
                    allowImplicitScrolling: true,
                    physics: lockSwipe
                        ? const NeverScrollableScrollPhysics()
                        : const SmoothMushafPagePhysics(
                            parent: ClampingScrollPhysics(),
                          ),
                    onPageChanged: _onPageChanged,
                    itemBuilder: (context, index) {
                      final pageNum = index + 1;
                      return _MushafBookTurnTransition(
                        controller: _pageController,
                        index: index,
                        isDark: mushafTheme.isDark,
                        reducedMotion: reducedMotion,
                        child: RepaintBoundary(
                          child: _MushafInteractivePageHost(
                            pageNumber: pageNum,
                            theme: mushafTheme,
                            externalZoomScale: externalZoom,
                            layoutCache: _layoutMemoryCache,
                            selectedAyahNotifier: _selectedAyahNotifier,
                            playbackCoordinator: _playbackCoordinator,
                            onPagerLockChanged: (locked) {
                              if (_currentPageNotifier.value == pageNum &&
                                  _pagerLockedNotifier.value != locked) {
                                _pagerLockedNotifier.value = locked;
                              }
                            },
                            onExternalZoomReset: () {
                              _pagerLockedNotifier.value = false;
                              if (externalZoom > 1.01) {
                                unawaited(
                                  ref.read(mushafZoomProvider.notifier).reset(),
                                );
                              }
                            },
                            onToggleChrome: () {
                              _chromeVisibleNotifier.value =
                                  !_chromeVisibleNotifier.value;
                            },
                            onAyahTapped: (ayah) {
                              _selectedAyahNotifier.value =
                                  AyahKey(ayah.sura, ayah.aya);
                              unawaited(
                                ref.read(lastReadProvider.notifier).savePosition(
                                      sura: ayah.sura,
                                      aya: ayah.aya,
                                      page: pageNum,
                                      mode: QuranReadingMode.mushaf,
                                      suraName: ayah.suraName,
                                    ),
                              );
                              showMushafAyahBottomSheet(
                                context: context,
                                ref: ref,
                                initialAyah: ayah,
                                onActiveAyahChanged: (nextAyah) {
                                  _selectedAyahNotifier.value =
                                      AyahKey(nextAyah.sura, nextAyah.aya);
                                  unawaited(
                                    ref
                                        .read(quranRepositoryProvider)
                                        .getMushafPageForAyah(
                                          nextAyah.sura,
                                          nextAyah.aya,
                                        )
                                        .then((targetPage) {
                                      if (mounted &&
                                          targetPage !=
                                              _currentPageNotifier.value) {
                                        _animateToPageSmoothly(targetPage);
                                      }
                                    }),
                                  );
                                },
                              );
                            },
                          ),
                        ),
                      );
                    },
                  );
                },
              ),
            ),

            // Non-intrusive floating "Return to Reciter" pill (Architecture Guide §4.3)
            Positioned(
              bottom: 12,
              left: 0,
              right: 0,
              child: Center(
                child: MushafReturnToReciterPill(
                  coordinator: _playbackCoordinator,
                  theme: mushafTheme,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Per-page host wiring [MushafPageLayout], a dedicated Layer-1
/// `ValueNotifier<HighlightOverlayState>`, [MushafGestureArbiter], and [MushafPageCanvas].
class _MushafInteractivePageHost extends ConsumerStatefulWidget {
  const _MushafInteractivePageHost({
    required this.pageNumber,
    required this.theme,
    required this.externalZoomScale,
    required this.layoutCache,
    required this.selectedAyahNotifier,
    required this.playbackCoordinator,
    required this.onPagerLockChanged,
    required this.onExternalZoomReset,
    required this.onToggleChrome,
    required this.onAyahTapped,
  });

  final int pageNumber;
  final MushafThemeData theme;
  final double externalZoomScale;
  final MushafLayoutMemoryCache layoutCache;
  final ValueNotifier<AyahKey?> selectedAyahNotifier;
  final MushafPlaybackCoordinator playbackCoordinator;
  final ValueChanged<bool> onPagerLockChanged;
  final VoidCallback onExternalZoomReset;
  final VoidCallback onToggleChrome;
  final ValueChanged<AyahItem> onAyahTapped;

  @override
  ConsumerState<_MushafInteractivePageHost> createState() =>
      _MushafInteractivePageHostState();
}

class _MushafInteractivePageHostState
    extends ConsumerState<_MushafInteractivePageHost> {
  final ValueNotifier<HighlightOverlayState> _highlightNotifier =
      ValueNotifier<HighlightOverlayState>(HighlightOverlayState.empty);

  Set<AyahKey> _pageBookmarks = const <AyahKey>{};

  @override
  void initState() {
    super.initState();
    widget.selectedAyahNotifier.addListener(_syncHighlightOverlay);
    widget.playbackCoordinator.addListener(_syncHighlightOverlay);
  }

  @override
  void didUpdateWidget(covariant _MushafInteractivePageHost oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.selectedAyahNotifier != widget.selectedAyahNotifier) {
      oldWidget.selectedAyahNotifier.removeListener(_syncHighlightOverlay);
      widget.selectedAyahNotifier.addListener(_syncHighlightOverlay);
    }
    if (oldWidget.playbackCoordinator != widget.playbackCoordinator) {
      oldWidget.playbackCoordinator.removeListener(_syncHighlightOverlay);
      widget.playbackCoordinator.addListener(_syncHighlightOverlay);
    }
  }

  @override
  void dispose() {
    widget.selectedAyahNotifier.removeListener(_syncHighlightOverlay);
    widget.playbackCoordinator.removeListener(_syncHighlightOverlay);
    _highlightNotifier.dispose();
    super.dispose();
  }

  void _syncHighlightOverlay() {
    final audioState = widget.playbackCoordinator.value;
    _highlightNotifier.value = HighlightOverlayState(
      activeAudioAyah: audioState.isReadAlongActive ? audioState.activeAyah : null,
      userSelectedAyah: widget.selectedAyahNotifier.value,
      bookmarkedAyahs: _pageBookmarks,
    );
  }

  @override
  Widget build(BuildContext context) {
    final repo = ref.read(quranRepositoryProvider);
    final syncPageData = repo.getCachedMushafPageSync(widget.pageNumber);
    final dataAsync = syncPageData != null
        ? AsyncData<MushafPageData>(syncPageData)
        : ref.watch(mushafPageDataProvider(widget.pageNumber));
    final pageData = dataAsync.asData?.value;

    final layout =
        pageData != null ? widget.layoutCache.getOrBuild(pageData) : null;

    // Watch bookmarks scoped to this page so Layer 1 & Layer 2 ribbons stay fresh
    final allBookmarks = ref.watch(quranBookmarksProvider);
    if (layout != null) {
      final filtered = <AyahKey>{
        for (final bm in allBookmarks)
          if (layout.segmentsByAyah.containsKey(AyahKey(bm.sura, bm.aya)))
            AyahKey(bm.sura, bm.aya),
      };
      _pageBookmarks = filtered;
    } else {
      _pageBookmarks = const <AyahKey>{};
    }
    _syncHighlightOverlay();

    return MushafGestureArbiter(
      pageNumber: widget.pageNumber,
      layout: layout,
      theme: widget.theme,
      externalZoomScale: widget.externalZoomScale,
      onPagerLockChanged: widget.onPagerLockChanged,
      onExternalZoomReset: widget.onExternalZoomReset,
      onToggleChrome: widget.onToggleChrome,
      onAyahTapped: (key) {
        final targetAyah = layout?.ayahFor(key);
        if (targetAyah != null) {
          widget.onAyahTapped(targetAyah);
        } else {
          widget.onToggleChrome();
        }
      },
      child: MushafPageCanvas(
        pageNumber: widget.pageNumber,
        layout: layout,
        theme: widget.theme,
        highlightListenable: _highlightNotifier,
      ),
    );
  }
}

/// GPU-composited book-turn depth & spine-shadow transition.
class _MushafBookTurnTransition extends StatelessWidget {
  const _MushafBookTurnTransition({
    required this.controller,
    required this.index,
    required this.isDark,
    required this.reducedMotion,
    required this.child,
  });

  final PageController controller;
  final int index;
  final bool isDark;
  final bool reducedMotion;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (reducedMotion) return child;

    return AnimatedBuilder(
      animation: controller,
      child: child,
      builder: (context, staticChild) {
        if (!controller.hasClients ||
            !controller.position.hasContentDimensions) {
          return staticChild!;
        }
        final current = controller.page ?? controller.initialPage.toDouble();
        final delta = (index - current).clamp(-1.0, 1.0);
        final absDelta = delta.abs();
        if (absDelta < 0.002) {
          return staticChild!;
        }

        final scale = 1.0 - (absDelta * 0.018);
        final dimAlpha = absDelta * (isDark ? 0.20 : 0.075);
        final spineAlpha =
            (1.0 - (absDelta - 0.5).abs() * 2.0).clamp(0.0, 1.0) *
                (isDark ? 0.28 : 0.14);
        final isOutgoingToRight = delta < 0;

        return Transform.scale(
          scale: scale,
          alignment: Alignment.center,
          child: Stack(
            fit: StackFit.expand,
            children: [
              staticChild!,
              if (dimAlpha > 0.005)
                IgnorePointer(
                  child: ColoredBox(
                    color: Colors.black.withValues(alpha: dimAlpha),
                  ),
                ),
              if (spineAlpha > 0.005)
                IgnorePointer(
                  child: Align(
                    alignment: isOutgoingToRight
                        ? Alignment.centerLeft
                        : Alignment.centerRight,
                    child: Container(
                      width: 24,
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: isOutgoingToRight
                              ? Alignment.centerLeft
                              : Alignment.centerRight,
                          end: isOutgoingToRight
                              ? Alignment.centerRight
                              : Alignment.centerLeft,
                          colors: [
                            Colors.black.withValues(alpha: spineAlpha),
                            Colors.transparent,
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}

/// Isolated AppBar listening only to [currentPageNotifier] so swipes never
/// rebuild the parent Scaffold or PageView.
class _MushafTopAppBar extends ConsumerWidget implements PreferredSizeWidget {
  const _MushafTopAppBar({
    required this.currentPageNotifier,
    required this.selectedAyahNotifier,
    required this.theme,
    required this.zoomScale,
    required this.onSwitchToVerseList,
  });

  final ValueNotifier<int> currentPageNotifier;
  final ValueNotifier<AyahKey?> selectedAyahNotifier;
  final MushafThemeData theme;
  final double zoomScale;
  final void Function(int sura, int aya) onSwitchToVerseList;

  @override
  Size get preferredSize => const Size.fromHeight(kToolbarHeight);

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final keepScreenOn = ref.watch(keepScreenOnProvider);

    return ValueListenableBuilder<int>(
      valueListenable: currentPageNotifier,
      builder: (context, currentPage, _) {
        final repo = ref.read(quranRepositoryProvider);
        final syncData = repo.getCachedMushafPageSync(currentPage);
        final pageDataAsync = syncData != null
            ? AsyncData<MushafPageData>(syncData)
            : ref.watch(mushafPageDataProvider(currentPage));

        final suraLabel = pageDataAsync.maybeWhen(
          data: (d) => d.primarySuraName.isNotEmpty
              ? 'سورة ${d.primarySuraName}'
              : 'المصحف الشريف',
          orElse: () => 'المصحف الشريف',
        );
        final juzLabel = pageDataAsync.maybeWhen(
          data: (d) => 'الجزء ${toArabicDigits(d.juz)}',
          orElse: () => '',
        );

        return AppBar(
          backgroundColor: theme.chromeBg,
          foregroundColor: theme.chromeFg,
          iconTheme: IconThemeData(color: theme.chromeFg),
          surfaceTintColor: Colors.transparent,
          leadingWidth: 42,
          titleSpacing: 0,
          title: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                suraLabel,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w800,
                  color: theme.chromeFg,
                ),
              ),
              Text(
                'صفحة ${toArabicDigits(currentPage)} من ٦٠٤${juzLabel.isNotEmpty ? ' · $juzLabel' : ''}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 10.8,
                  color: theme.chromeMuted,
                ),
              ),
            ],
          ),
          actions: [
            IconButton(
              tooltip: 'تصغير الصفحة (A-)',
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints(minWidth: 28, minHeight: 36),
              onPressed: zoomScale > 1.01
                  ? () => ref.read(mushafZoomProvider.notifier).step(-0.2)
                  : null,
              icon: Text(
                'A-',
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w800,
                  color: zoomScale > 1.01
                      ? theme.chromeFg
                      : theme.chromeMuted.withValues(alpha: 0.45),
                ),
              ),
            ),
            IconButton(
              tooltip: 'تكبير الصفحة (A+)',
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints(minWidth: 28, minHeight: 36),
              onPressed: zoomScale < 2.49
                  ? () => ref.read(mushafZoomProvider.notifier).step(0.2)
                  : null,
              icon: Text(
                'A+',
                style: TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w800,
                  color: zoomScale < 2.49
                      ? theme.chromeAccent
                      : theme.chromeMuted.withValues(alpha: 0.45),
                ),
              ),
            ),
            IconButton(
              tooltip: theme.isDark ? 'الوضع النهاري الورقي' : 'الوضع الليلي',
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints(minWidth: 30, minHeight: 36),
              onPressed: () {
                final nextDark = !theme.isDark;
                unawaited(
                  ref.read(mushafNightModeProvider.notifier).setEnabled(nextDark),
                );
              },
              icon: Icon(
                theme.isDark
                    ? Icons.light_mode_outlined
                    : Icons.dark_mode_outlined,
                size: 19,
                color: theme.chromeFg,
              ),
            ),
            IconButton(
              tooltip: 'عرض الآيات',
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints(minWidth: 30, minHeight: 36),
              onPressed: () {
                final target = pageDataAsync.maybeWhen(
                  data: (d) => d.ayahs.isNotEmpty
                      ? (d.ayahs.first.sura, d.ayahs.first.aya)
                      : (1, 1),
                  orElse: () => (1, 1),
                );
                final selected = selectedAyahNotifier.value;
                onSwitchToVerseList(
                  selected?.surah ?? target.$1,
                  selected?.ayah ?? target.$2,
                );
              },
              icon: Icon(
                Icons.view_agenda_outlined,
                size: 20,
                color: theme.chromeAccent,
              ),
            ),
            PopupMenuButton<String>(
              tooltip: 'خيارات المصحف',
              iconColor: theme.chromeFg,
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints(minWidth: 32, minHeight: 36),
              onSelected: (value) {
                if (value == 'reset_zoom') {
                  unawaited(ref.read(mushafZoomProvider.notifier).reset());
                } else if (value == 'wakelock') {
                  unawaited(ref.read(keepScreenOnProvider.notifier).toggle());
                } else if (value.startsWith('theme:')) {
                  final parsed =
                      MushafPaperTheme.tryParse(value.substring('theme:'.length));
                  if (parsed != null) {
                    unawaited(
                      ref.read(mushafPaperThemeProvider.notifier).setTheme(parsed),
                    );
                  }
                }
              },
              itemBuilder: (_) => [
                for (final mode in MushafPaperTheme.values)
                  PopupMenuItem<String>(
                    value: 'theme:${mode.storageKey}',
                    child: Row(
                      children: [
                        Icon(
                          theme.mode == mode
                              ? Icons.radio_button_checked_rounded
                              : Icons.radio_button_off_rounded,
                          size: 18,
                          color: theme.mode == mode ? AppColors.goldPrimary : null,
                        ),
                        const SizedBox(width: 10),
                        Text(mode.labelAr),
                      ],
                    ),
                  ),
                const PopupMenuDivider(),
                if (zoomScale > 1.01)
                  const PopupMenuItem(
                    value: 'reset_zoom',
                    child: Row(
                      children: [
                        Icon(Icons.zoom_out_map_rounded, size: 19),
                        SizedBox(width: 10),
                        Text('إعادة التكبير إلى ١٠٠٪'),
                      ],
                    ),
                  ),
                PopupMenuItem(
                  value: 'wakelock',
                  child: Row(
                    children: [
                      Icon(
                        keepScreenOn
                            ? Icons.screen_lock_portrait_outlined
                            : Icons.phonelink_lock_outlined,
                        size: 19,
                        color: keepScreenOn ? AppColors.goldPrimary : null,
                      ),
                      const SizedBox(width: 10),
                      Text(
                        keepScreenOn
                            ? 'إيقاف إبقاء الشاشة مضاءة'
                            : 'إبقاء الشاشة مضاءة',
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ],
        );
      },
    );
  }
}

/// Isolated bottom page slider & read-along toolbar listening only to [currentPageNotifier].
class _MushafBottomBar extends ConsumerWidget {
  const _MushafBottomBar({
    required this.currentPageNotifier,
    required this.theme,
    required this.onJumpToPage,
    required this.onStepPage,
  });

  final ValueNotifier<int> currentPageNotifier;
  final MushafThemeData theme;
  final ValueChanged<int> onJumpToPage;
  final ValueChanged<int> onStepPage;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return ValueListenableBuilder<int>(
      valueListenable: currentPageNotifier,
      builder: (context, currentPage, _) {
        final repo = ref.read(quranRepositoryProvider);
        final syncData = repo.getCachedMushafPageSync(currentPage);
        final pageDataAsync = syncData != null
            ? AsyncData<MushafPageData>(syncData)
            : ref.watch(mushafPageDataProvider(currentPage));

        return Container(
          padding: const EdgeInsets.fromLTRB(12, 4, 12, 8),
          decoration: BoxDecoration(
            color: theme.chromeBg,
            border: Border(top: BorderSide(color: theme.chromeBorder)),
          ),
          child: SafeArea(
            top: false,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    IconButton(
                      tooltip: 'الصفحة السابقة',
                      color: theme.chromeFg,
                      onPressed: currentPage > 1
                          ? () => onStepPage(currentPage - 1)
                          : null,
                      icon: const Icon(Icons.chevron_right_rounded),
                    ),
                    Expanded(
                      child: SliderTheme(
                        data: SliderTheme.of(context).copyWith(
                          activeTrackColor: theme.chromeAccent,
                          thumbColor: theme.chromeAccent,
                          inactiveTrackColor:
                              theme.chromeAccent.withValues(alpha: 0.22),
                        ),
                        child: Slider(
                          value: currentPage.toDouble(),
                          min: 1,
                          max: 604,
                          divisions: 603,
                          label: 'صفحة ${toArabicDigits(currentPage)}',
                          onChanged: (v) => onJumpToPage(v.round()),
                        ),
                      ),
                    ),
                    IconButton(
                      tooltip: 'الصفحة التالية',
                      color: theme.chromeFg,
                      onPressed: currentPage < 604
                          ? () => onStepPage(currentPage + 1)
                          : null,
                      icon: const Icon(Icons.chevron_left_rounded),
                    ),
                  ],
                ),
                MushafReadAlongToolbar(
                  currentPage: currentPage,
                  firstSuraOnPage: pageDataAsync.maybeWhen(
                    data: (d) => d.ayahs.isNotEmpty ? d.ayahs.first.sura : 1,
                    orElse: () => 1,
                  ),
                  firstAyaOnPage: pageDataAsync.maybeWhen(
                    data: (d) => d.ayahs.isNotEmpty ? d.ayahs.first.aya : 1,
                    orElse: () => 1,
                  ),
                  primarySuraName: pageDataAsync.maybeWhen(
                    data: (d) => d.primarySuraName,
                    orElse: () => '',
                  ),
                  darkPaper: theme.isDark,
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
