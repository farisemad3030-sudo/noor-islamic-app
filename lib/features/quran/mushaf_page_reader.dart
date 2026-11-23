import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_colors.dart';
import '../audio/audio_models.dart';
import '../audio/audio_providers.dart';
import '../audio/read_along_controls.dart';
import 'mushaf_font_service.dart';
import 'quran_models.dart';
import 'quran_providers.dart';
import 'tafsir_sheet.dart';
import 'widgets/surah_header_banner.dart';

/// Authentic 604-page 15-line Madinah Mushaf reader (1441H / QPC V2 layout)
/// with spaced/justified word rendering, independent paper/night toggle,
/// dynamic per-page KFGQPC glyph font caching, and interactive Tafsir sheet.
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
  late int _currentPage = widget.initialPage.clamp(1, 604);
  (int, int)? _selectedVerse;
  bool _chromeVisible = true;
  Timer? _savePageDebounce;

  @override
  void initState() {
    super.initState();
    if (widget.initialHighlightedSura != null &&
        widget.initialHighlightedAya != null) {
      _selectedVerse = (
        widget.initialHighlightedSura!,
        widget.initialHighlightedAya!,
      );
    }
  }

  @override
  void dispose() {
    _savePageDebounce?.cancel();
    _pageController.dispose();
    super.dispose();
  }

  void _jumpToPage(int page) {
    final safe = page.clamp(1, 604);
    if (_pageController.hasClients) {
      _pageController.jumpToPage(safe - 1);
    }
    setState(() => _currentPage = safe);
  }

  void _onPageChanged(int index) {
    final nextPage = (index + 1).clamp(1, 604);
    setState(() {
      _currentPage = nextPage;
      _selectedVerse = null;
    });
    // Prefetch adjacent pages & fonts silently; debounce SharedPreferences disk write
    // so rapid page flips stay 60/120fps with zero I/O stutter.
    ref.read(quranRepositoryProvider).prefetchNeighborPages(nextPage);
    ref.read(mushafFontServiceProvider).prefetchNeighbors(nextPage);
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

  Future<void> _openOfflineFontsDialog() async {
    final fontSvc = ref.read(mushafFontServiceProvider);
    final initialCached = await fontSvc.countCachedPages();
    if (!mounted) return;

    await showDialog<void>(
      context: context,
      builder: (ctx) => _OfflineMushafFontsDialog(
        fontService: fontSvc,
        initialCached: initialCached,
        onFinished: () {
          ref.invalidate(mushafPageFontProvider(_currentPage));
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final pageDataAsync = ref.watch(mushafPageDataProvider(_currentPage));
    final nightOverride = ref.watch(mushafNightModeProvider);
    final keepScreenOn = ref.watch(keepScreenOnProvider);
    final zoomScale = ref.watch(mushafZoomProvider);
    final audioSnap = ref.watch(audioSnapshotProvider).asData?.value;
    final isSystemDark = Theme.of(context).brightness == Brightness.dark;
    final darkPaper = nightOverride ?? isSystemDark;

    // Auto-turn Mushaf page when read-along playback crosses a page boundary.
    ref.listen<AsyncValue<AudioPlayerSnapshot>>(audioSnapshotProvider, (prev, next) {
      final snap = next.asData?.value;
      if (snap == null ||
          snap.mode != AudioPlaybackMode.ayahReadAlong ||
          !snap.isPlaying ||
          snap.activePage == null) {
        return;
      }
      final targetPage = resolveAutoTurnPage(
        currentPage: _currentPage,
        activeAyahPage: snap.activePage!,
      );
      if (targetPage != null && _pageController.hasClients) {
        unawaited(
          _pageController.animateToPage(
            targetPage - 1,
            duration: const Duration(milliseconds: 260),
            curve: Curves.easeOutCubic,
          ),
        );
      }
    });

    final activeRecitedVerse =
        (audioSnap != null &&
                audioSnap.mode == AudioPlaybackMode.ayahReadAlong &&
                audioSnap.activeSura != null &&
                audioSnap.activeAya != null)
            ? (audioSnap.activeSura!, audioSnap.activeAya!)
            : null;
    final effectiveHighlight = activeRecitedVerse ?? _selectedVerse;

    final paperBg =
        darkPaper ? const Color(0xFF0A1712) : const Color(0xFFFBF8F0);
    final chromeBg = darkPaper
        ? AppColors.darkSurface
        : const Color(0xFFFFFFFF);
    final chromeFg =
        darkPaper ? AppColors.darkTextPrimary : AppColors.lightTextPrimary;
    final chromeMuted =
        darkPaper ? AppColors.darkTextSecondary : AppColors.lightTextSecondary;
    final chromeAccent =
        darkPaper ? AppColors.goldBright : AppColors.emeraldPrimary;
    final chromeBorder =
        darkPaper ? AppColors.darkBorder : const Color(0xFFE3E0D5);

    final suraLabel = pageDataAsync.maybeWhen(
      data: (d) =>
          d.primarySuraName.isNotEmpty ? 'سورة ${d.primarySuraName}' : 'المصحف الشريف',
      orElse: () => 'المصحف الشريف',
    );
    final juzLabel = pageDataAsync.maybeWhen(
      data: (d) => 'الجزء ${toArabicDigits(d.juz)}',
      orElse: () => '',
    );

    return Scaffold(
      backgroundColor: paperBg,
      appBar: _chromeVisible
          ? AppBar(
              backgroundColor: chromeBg,
              foregroundColor: chromeFg,
              iconTheme: IconThemeData(color: chromeFg),
              surfaceTintColor: Colors.transparent,
              title: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    suraLabel,
                    style: TextStyle(
                      fontSize: 16.5,
                      fontWeight: FontWeight.w800,
                      color: chromeFg,
                    ),
                  ),
                  Text(
                    'صفحة ${toArabicDigits(_currentPage)} من ٦٠٤${juzLabel.isNotEmpty ? ' · $juzLabel' : ''}',
                    style: TextStyle(
                      fontSize: 11.5,
                      color: chromeMuted,
                    ),
                  ),
                ],
              ),
              actions: [
                IconButton(
                  tooltip: 'تصغير الخط (A-)',
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(minWidth: 32, minHeight: 36),
                  onPressed: zoomScale > 0.76
                      ? () => ref.read(mushafZoomProvider.notifier).step(-0.15)
                      : null,
                  icon: Text(
                    'A-',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w800,
                      color: zoomScale > 0.76
                          ? chromeFg
                          : chromeMuted.withValues(alpha: 0.45),
                    ),
                  ),
                ),
                IconButton(
                  tooltip: 'تكبير الخط (A+)',
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(minWidth: 32, minHeight: 36),
                  onPressed: zoomScale < 1.79
                      ? () => ref.read(mushafZoomProvider.notifier).step(0.15)
                      : null,
                  icon: Text(
                    'A+',
                    style: TextStyle(
                      fontSize: 14.5,
                      fontWeight: FontWeight.w800,
                      color: zoomScale < 1.79
                          ? chromeAccent
                          : chromeMuted.withValues(alpha: 0.45),
                    ),
                  ),
                ),
                IconButton(
                  tooltip: darkPaper ? 'الوضع النهاري الورقي' : 'الوضع الليلي',
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(minWidth: 34, minHeight: 36),
                  onPressed: () => ref
                      .read(mushafNightModeProvider.notifier)
                      .toggleFromEffective(darkPaper),
                  icon: Icon(
                    darkPaper
                        ? Icons.light_mode_outlined
                        : Icons.dark_mode_outlined,
                    size: 20,
                    color: chromeFg,
                  ),
                ),
                IconButton(
                  tooltip: 'عرض الآيات',
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(minWidth: 34, minHeight: 36),
                  onPressed: () {
                    final target = pageDataAsync.maybeWhen(
                      data: (d) => d.ayahs.isNotEmpty
                          ? (d.ayahs.first.sura, d.ayahs.first.aya)
                          : (1, 1),
                      orElse: () => (1, 1),
                    );
                    widget.onSwitchToVerseList(
                      _selectedVerse?.$1 ?? target.$1,
                      _selectedVerse?.$2 ?? target.$2,
                    );
                  },
                  icon: Icon(
                    Icons.view_agenda_outlined,
                    size: 20,
                    color: chromeAccent,
                  ),
                ),
                PopupMenuButton<String>(
                  tooltip: 'خيارات المصحف',
                  iconColor: chromeFg,
                  onSelected: (value) {
                    if (value == 'fonts') {
                      _openOfflineFontsDialog();
                    } else if (value == 'wakelock') {
                      ref.read(keepScreenOnProvider.notifier).toggle();
                    }
                  },
                  itemBuilder: (_) => [
                    const PopupMenuItem(
                      value: 'fonts',
                      child: Row(
                        children: [
                          Icon(Icons.download_for_offline_outlined, size: 19),
                          SizedBox(width: 10),
                          Text('تحميل خطوط المصحف (٦٠٤)'),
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
            )
          : null,
      body: SafeArea(
        top: !_chromeVisible,
        bottom: !_chromeVisible,
        child: Directionality(
          textDirection: TextDirection.rtl,
          child: PageView.builder(
            controller: _pageController,
            itemCount: 604,
            allowImplicitScrolling: true,
            physics: const PageScrollPhysics(
              parent: ClampingScrollPhysics(),
            ),
            onPageChanged: _onPageChanged,
            itemBuilder: (context, index) {
              final pageNum = index + 1;
              return RepaintBoundary(
                child: _SingleMushafPage(
                  pageNumber: pageNum,
                  darkPaper: darkPaper,
                  zoomScale: zoomScale,
                  selectedVerse: effectiveHighlight,
                  onToggleChrome: () =>
                      setState(() => _chromeVisible = !_chromeVisible),
                  onAyahTapped: (ayah) {
                    setState(() => _selectedVerse = (ayah.sura, ayah.aya));
                    unawaited(
                      ref.read(lastReadProvider.notifier).savePosition(
                            sura: ayah.sura,
                            aya: ayah.aya,
                            page: pageNum,
                            mode: QuranReadingMode.mushaf,
                            suraName: ayah.suraName,
                          ),
                    );
                    showAyahTafsirSheet(
                      context: context,
                      ref: ref,
                      ayah: ayah,
                    );
                  },
                ),
              );
            },
          ),
        ),
      ),
      bottomNavigationBar: _chromeVisible
          ? Container(
              padding: const EdgeInsets.fromLTRB(12, 4, 12, 8),
              decoration: BoxDecoration(
                color: chromeBg,
                border: Border(top: BorderSide(color: chromeBorder)),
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
                          color: chromeFg,
                          onPressed: _currentPage > 1
                              ? () => _jumpToPage(_currentPage - 1)
                              : null,
                          icon: const Icon(Icons.chevron_right_rounded),
                        ),
                        Expanded(
                          child: SliderTheme(
                            data: SliderTheme.of(context).copyWith(
                              activeTrackColor: chromeAccent,
                              thumbColor: chromeAccent,
                              inactiveTrackColor:
                                  chromeAccent.withValues(alpha: 0.22),
                            ),
                            child: Slider(
                              value: _currentPage.toDouble(),
                              min: 1,
                              max: 604,
                              divisions: 603,
                              label: 'صفحة ${toArabicDigits(_currentPage)}',
                              onChanged: (v) => _jumpToPage(v.round()),
                            ),
                          ),
                        ),
                        IconButton(
                          tooltip: 'الصفحة التالية',
                          color: chromeFg,
                          onPressed: _currentPage < 604
                              ? () => _jumpToPage(_currentPage + 1)
                              : null,
                          icon: const Icon(Icons.chevron_left_rounded),
                        ),
                      ],
                    ),
                    MushafReadAlongToolbar(
                      currentPage: _currentPage,
                      firstSuraOnPage: pageDataAsync.maybeWhen(
                        data: (d) =>
                            d.ayahs.isNotEmpty ? d.ayahs.first.sura : 1,
                        orElse: () => 1,
                      ),
                      firstAyaOnPage: pageDataAsync.maybeWhen(
                        data: (d) =>
                            d.ayahs.isNotEmpty ? d.ayahs.first.aya : 1,
                        orElse: () => 1,
                      ),
                      primarySuraName: pageDataAsync.maybeWhen(
                        data: (d) => d.primarySuraName,
                        orElse: () => '',
                      ),
                      darkPaper: darkPaper,
                    ),
                  ],
                ),
              ),
            )
          : null,
    );
  }
}

class _SingleMushafPage extends ConsumerWidget {
  const _SingleMushafPage({
    required this.pageNumber,
    required this.darkPaper,
    required this.zoomScale,
    required this.selectedVerse,
    required this.onToggleChrome,
    required this.onAyahTapped,
  });

  final int pageNumber;
  final bool darkPaper;
  final double zoomScale;
  final (int, int)? selectedVerse;
  final VoidCallback onToggleChrome;
  final void Function(AyahItem ayah) onAyahTapped;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final repo = ref.read(quranRepositoryProvider);
    final fontSvc = ref.read(mushafFontServiceProvider);
    final syncPageData = repo.getCachedMushafPageSync(pageNumber);
    final syncFont = fontSvc.getLoadedSync(pageNumber);

    final dataAsync = syncPageData != null
        ? AsyncData<MushafPageData>(syncPageData)
        : ref.watch(mushafPageDataProvider(pageNumber));
    final fontAsync = syncFont != null
        ? AsyncData<MushafFontResult>(syncFont)
        : ref.watch(mushafPageFontProvider(pageNumber));

    // Warm neighbor pages quietly in the bounded LRU cache
    repo.prefetchNeighborPages(pageNumber);

    return dataAsync.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (err, _) => Center(child: Text('تعذّر تحميل الصفحة: $err')),
      data: (pageData) {
        final ayahLookup = <(int, int), AyahItem>{
          for (final a in pageData.ayahs) (a.sura, a.aya): a,
        };

        final fontResult = fontAsync.asData?.value;
        final isDownloadingFont = fontAsync.isLoading;
        final isQpcReady = fontResult?.status == MushafFontStatus.ready;
        final isOfflineFallback =
            fontResult?.status == MushafFontStatus.offlineFallback;

        // Distinct surah names present on this page (for top 1441H page header)
        final pageSuras = <String>[];
        for (final a in pageData.ayahs) {
          final name = pageData.suraNames[a.sura];
          if (name != null && !pageSuras.contains(name)) {
            pageSuras.add(name);
          }
        }
        final surasHeaderText =
            pageSuras.map((n) => 'سورة $n').join(' · ');

        final outerMatColor = darkPaper
            ? const Color(0xFF132C22)
            : const Color(0xFFC4E5CB);
        final innerPaperColor = darkPaper
            ? const Color(0xFF0C1B15)
            : const Color(0xFFFFFDF7);
        final innerBorderColor = darkPaper
            ? AppColors.goldPrimary.withValues(alpha: 0.45)
            : const Color(0xFF74B88B);
        final marginTextColor = darkPaper
            ? AppColors.goldBright.withValues(alpha: 0.85)
            : const Color(0xFF1C4630);

        return GestureDetector(
          behavior: HitTestBehavior.translucent,
          onTap: onToggleChrome,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(8, 4, 8, 4),
            child: Column(
              children: [
                if (isDownloadingFont || isOfflineFallback)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 4),
                    child: _FontStatusBanner(
                      pageNumber: pageNumber,
                      isLoading: isDownloadingFont,
                      darkPaper: darkPaper,
                      onRetry: () =>
                          ref.invalidate(mushafPageFontProvider(pageNumber)),
                    ),
                  ),
                // 1441H Top Margin Header (Juz name on right, Surah names on left)
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 2,
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        juzTitleAr(pageData.juz),
                        style: TextStyle(
                          fontFamily: 'Amiri',
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                          color: marginTextColor,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Flexible(
                        child: Text(
                          surasHeaderText,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontFamily: 'Amiri',
                            fontSize: 12.5,
                            fontWeight: FontWeight.w700,
                            color: marginTextColor,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                if ((zoomScale - 1.0).abs() > 0.02)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 3),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(12),
                      onTap: () => ref.read(mushafZoomProvider.notifier).reset(),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 2.5,
                        ),
                        decoration: BoxDecoration(
                          color: AppColors.goldPrimary.withValues(alpha: 0.16),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Text(
                          'حجم الخط ${toArabicDigits((zoomScale * 100).round())}٪ · إعادة ١٠٠٪',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: darkPaper
                                ? AppColors.goldBright
                                : AppColors.emeraldPrimary,
                          ),
                        ),
                      ),
                    ),
                  ),
                // Ornamental 1441H Double-Bordered Frame — ALWAYS preserved inside screen width!
                Expanded(
                  child: Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(4.5),
                    decoration: BoxDecoration(
                      color: outerMatColor,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: innerBorderColor.withValues(alpha: 0.7),
                        width: 1.0,
                      ),
                    ),
                    child: Container(
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: innerPaperColor,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: innerBorderColor,
                          width: 1.1,
                        ),
                      ),
                      child: zoomScale > 1.01
                          ? _MushafReflowCanvas(
                              pageData: pageData,
                              ayahLookup: ayahLookup,
                              fontFamily: isQpcReady
                                  ? fontResult!.familyName
                                  : 'Amiri',
                              useQpcGlyphs: isQpcReady,
                              darkPaper: darkPaper,
                              zoomScale: zoomScale,
                              selectedVerse: selectedVerse,
                              onAyahTapped: onAyahTapped,
                            )
                          : _Mushaf15LineCanvas(
                              pageData: pageData,
                              ayahLookup: ayahLookup,
                              fontFamily: isQpcReady
                                  ? fontResult!.familyName
                                  : 'Amiri',
                              useQpcGlyphs: isQpcReady,
                              darkPaper: darkPaper,
                              zoomScale: zoomScale,
                              selectedVerse: selectedVerse,
                              onAyahTapped: onAyahTapped,
                            ),
                    ),
                  ),
                ),
                // Bottom centered page number (1441H style)
                Padding(
                  padding: const EdgeInsets.only(top: 2),
                  child: Text(
                    toArabicDigits(pageNumber),
                    style: TextStyle(
                      fontFamily: 'Amiri',
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: marginTextColor,
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _FontStatusBanner extends StatelessWidget {
  const _FontStatusBanner({
    required this.pageNumber,
    required this.isLoading,
    required this.darkPaper,
    required this.onRetry,
  });

  final int pageNumber;
  final bool isLoading;
  final bool darkPaper;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final textColor =
        darkPaper ? AppColors.darkTextPrimary : AppColors.lightTextPrimary;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: darkPaper
            ? AppColors.darkSurface
            : AppColors.emeraldPrimary.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (isLoading) ...[
            const SizedBox(
              width: 12,
              height: 12,
              child: CircularProgressIndicator(strokeWidth: 2),
            ),
            const SizedBox(width: 8),
            Text(
              'جاري تحميل خط مصحف المدينة (ص ${toArabicDigits(pageNumber)})...',
              style: TextStyle(fontSize: 11, color: textColor),
            ),
          ] else ...[
            const Icon(
              Icons.wifi_off_rounded,
              size: 14,
              color: AppColors.goldPrimary,
            ),
            const SizedBox(width: 6),
            Text(
              'عرض بالخط العثماني المدمج (خط الصفحة غير مُحمَّل)',
              style: TextStyle(fontSize: 11, color: textColor),
            ),
            const SizedBox(width: 6),
            GestureDetector(
              onTap: onRetry,
              child: const Text(
                'تحديث',
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w800,
                  color: AppColors.goldPrimary,
                  decoration: TextDecoration.underline,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _Mushaf15LineCanvas extends StatelessWidget {
  const _Mushaf15LineCanvas({
    required this.pageData,
    required this.ayahLookup,
    required this.fontFamily,
    required this.useQpcGlyphs,
    required this.darkPaper,
    required this.zoomScale,
    required this.selectedVerse,
    required this.onAyahTapped,
  });

  final MushafPageData pageData;
  final Map<(int, int), AyahItem> ayahLookup;
  final String fontFamily;
  final bool useQpcGlyphs;
  final bool darkPaper;
  final double zoomScale;
  final (int, int)? selectedVerse;
  final void Function(AyahItem ayah) onAyahTapped;

  @override
  Widget build(BuildContext context) {
    final surasStarting = pageData.surasStartingOnPage;
    final headerAtLine = <int, int>{};
    final basmalaAtLine = <int, int>{};
    final extraTopSuras = <int>[];

    for (final entry in surasStarting.entries) {
      final sura = entry.key;
      final firstLine = entry.value;
      if (sura == 1 || sura == 9) {
        if (firstLine >= 2) {
          headerAtLine[firstLine - 1] = sura;
        } else {
          extraTopSuras.add(sura);
        }
      } else {
        if (firstLine >= 3) {
          headerAtLine[firstLine - 2] = sura;
          basmalaAtLine[firstLine - 1] = sura;
        } else if (firstLine == 2) {
          extraTopSuras.add(sura);
          basmalaAtLine[1] = sura;
        } else {
          extraTopSuras.add(sura);
        }
      }
    }

    final isOpeningFrame =
        pageData.pageNumber == 1 || pageData.pageNumber == 2;
    final visibleLines = isOpeningFrame
        ? List<int>.generate(8, (i) => i + 1)
        : List<int>.generate(15, (i) => i + 1);

    final inkColor =
        darkPaper ? const Color(0xFFF3EFE4) : const Color(0xFF171512);
    final verseEndColor =
        darkPaper ? AppColors.goldBright : const Color(0xFF1F7A52);

    return LayoutBuilder(
      builder: (context, constraints) {
        final lineWidth = constraints.maxWidth;
        return Column(
          mainAxisAlignment: isOpeningFrame
              ? MainAxisAlignment.center
              : MainAxisAlignment.spaceBetween,
          children: [
            for (final extraSura in extraTopSuras)
              Padding(
                padding: const EdgeInsets.only(bottom: 3),
                child: SurahHeaderBanner(
                  suraNumber: extraSura,
                  suraName: pageData.suraNames[extraSura] ?? '',
                  compact: true,
                  nightPaperMode: darkPaper,
                ),
              ),
            for (final lineNum in visibleLines)
              Flexible(
                flex: 1,
                fit: isOpeningFrame ? FlexFit.loose : FlexFit.tight,
                child: Padding(
                  padding: EdgeInsets.symmetric(
                    vertical: isOpeningFrame ? 4 : 0.5,
                  ),
                  child: _buildSlot(
                    lineNum: lineNum,
                    lineWidth: lineWidth,
                    isOpeningFrame: isOpeningFrame,
                    headerSura: headerAtLine[lineNum],
                    hasBasmala: basmalaAtLine.containsKey(lineNum),
                    nextLineIsHeader: headerAtLine.containsKey(lineNum + 1),
                    tokens: pageData.tokensByLine[lineNum],
                    inkColor: inkColor,
                    verseEndColor: verseEndColor,
                  ),
                ),
              ),
          ],
        );
      },
    );
  }

  Widget _buildSlot({
    required int lineNum,
    required double lineWidth,
    required bool isOpeningFrame,
    required int? headerSura,
    required bool hasBasmala,
    required bool nextLineIsHeader,
    required List<MushafToken>? tokens,
    required Color inkColor,
    required Color verseEndColor,
  }) {
    if (headerSura != null) {
      return Center(
        child: SurahHeaderBanner(
          suraNumber: headerSura,
          suraName: pageData.suraNames[headerSura] ?? '',
          compact: true,
          nightPaperMode: darkPaper,
        ),
      );
    }
    if (hasBasmala) {
      return BasmalaLine(
        compact: true,
        nightPaperMode: darkPaper,
      );
    }
    if (tokens == null || tokens.isEmpty) {
      return const SizedBox.shrink();
    }

    // Justify full Mushaf lines edge-to-edge across the frame width; keep
    // opening pages (1 & 2) and short closing Surah lines naturally centered.
    final shouldJustify = !isOpeningFrame &&
        !nextLineIsHeader &&
        tokens.length >= 7;

    final tokenWidgets = <Widget>[];
    for (var i = 0; i < tokens.length; i++) {
      final token = tokens[i];
      final ayah = ayahLookup[(token.sura, token.aya)];
      final isSelected = selectedVerse == (token.sura, token.aya);

      final displayText = useQpcGlyphs
          ? token.codeV2
          : (token.isAyahEnd
              ? '﴿${toArabicDigits(token.aya)}﴾'
              : token.textUthmani);

      // Guaranteed visual breathing gap between adjacent QPC V2 word glyphs
      // (p{page}.ttf maps no ASCII space glyph, so words must carry explicit padding).
      final double horizontalPad = token.isAyahEnd
          ? (shouldJustify ? 2.0 : 3.0)
          : (shouldJustify ? 3.2 : 4.2);

      final textWidget = Padding(
        padding: EdgeInsets.symmetric(horizontal: horizontalPad),
        child: Text(
          displayText,
          textDirection: TextDirection.rtl,
          maxLines: 1,
          textHeightBehavior: const TextHeightBehavior(
            applyHeightToFirstAscent: true,
            applyHeightToLastDescent: true,
          ),
          style: TextStyle(
            fontFamily: fontFamily,
            fontSize: (useQpcGlyphs ? 23.0 : 20.5) * zoomScale,
            height: useQpcGlyphs ? 1.52 : 1.58,
            color: token.isAyahEnd ? verseEndColor : inkColor,
          ),
        ),
      );

      tokenWidgets.add(
        GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: ayah != null ? () => onAyahTapped(ayah) : null,
          child: isSelected
              ? DecoratedBox(
                  decoration: BoxDecoration(
                    color: AppColors.goldPrimary.withValues(
                      alpha: darkPaper ? 0.28 : 0.22,
                    ),
                    borderRadius: BorderRadius.circular(5),
                  ),
                  child: textWidget,
                )
              : textWidget,
        ),
      );
    }

    if (shouldJustify) {
      return Align(
        alignment: Alignment.center,
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: ConstrainedBox(
            constraints: BoxConstraints(minWidth: lineWidth),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              crossAxisAlignment: CrossAxisAlignment.center,
              textDirection: TextDirection.rtl,
              children: tokenWidgets,
            ),
          ),
        ),
      );
    }

    return Center(
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.center,
          textDirection: TextDirection.rtl,
          children: tokenWidgets,
        ),
      ),
    );
  }
}

/// Reflowed vertical-scroll Mushaf canvas used when the user enlarges font size
/// (`zoomScale > 1.0`): keeps the ornamental 1441H border intact on screen while
/// wrapping enlarged QPC V2 words cleanly across lines without horizontal clipping.
class _MushafReflowCanvas extends StatelessWidget {
  const _MushafReflowCanvas({
    required this.pageData,
    required this.ayahLookup,
    required this.fontFamily,
    required this.useQpcGlyphs,
    required this.darkPaper,
    required this.zoomScale,
    required this.selectedVerse,
    required this.onAyahTapped,
  });

  final MushafPageData pageData;
  final Map<(int, int), AyahItem> ayahLookup;
  final String fontFamily;
  final bool useQpcGlyphs;
  final bool darkPaper;
  final double zoomScale;
  final (int, int)? selectedVerse;
  final void Function(AyahItem ayah) onAyahTapped;

  @override
  Widget build(BuildContext context) {
    final inkColor =
        darkPaper ? const Color(0xFFF3EFE4) : const Color(0xFF171512);
    final verseEndColor =
        darkPaper ? AppColors.goldBright : const Color(0xFF1F7A52);

    // Flatten tokens in reading order while grouping consecutive tokens per surah.
    final sortedLines = pageData.tokensByLine.keys.toList()..sort();
    final sections = <({int sura, bool showHeader, List<MushafToken> tokens})>[];
    for (final line in sortedLines) {
      for (final token in pageData.tokensByLine[line]!) {
        final startsHere = token.aya == 1 &&
            token.position == 1 &&
            pageData.surasStartingOnPage.containsKey(token.sura);
        if (sections.isEmpty || sections.last.sura != token.sura) {
          sections.add((
            sura: token.sura,
            showHeader: startsHere,
            tokens: <MushafToken>[token],
          ));
        } else {
          sections.last.tokens.add(token);
        }
      }
    }

    final fontSize = (useQpcGlyphs ? 23.0 : 20.5) * zoomScale;

    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 2),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final sec in sections) ...[
            if (sec.showHeader) ...[
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: SurahHeaderBanner(
                  suraNumber: sec.sura,
                  suraName: pageData.suraNames[sec.sura] ?? '',
                  compact: true,
                  nightPaperMode: darkPaper,
                ),
              ),
              if (sec.sura != 1 && sec.sura != 9)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: BasmalaLine(
                    compact: false,
                    nightPaperMode: darkPaper,
                  ),
                ),
            ],
            Wrap(
              textDirection: TextDirection.rtl,
              alignment: WrapAlignment.center,
              runAlignment: WrapAlignment.center,
              spacing: 7.0 * zoomScale.clamp(1.0, 1.45),
              runSpacing: 10.0 * zoomScale.clamp(1.0, 1.35),
              children: [
                for (final token in sec.tokens)
                  GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () {
                      final ayah = ayahLookup[(token.sura, token.aya)];
                      if (ayah != null) onAyahTapped(ayah);
                    },
                    child: DecoratedBox(
                      decoration: selectedVerse == (token.sura, token.aya)
                          ? BoxDecoration(
                              color: AppColors.goldPrimary.withValues(
                                alpha: darkPaper ? 0.28 : 0.22,
                              ),
                              borderRadius: BorderRadius.circular(6),
                            )
                          : const BoxDecoration(),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 4,
                          vertical: 2,
                        ),
                        child: Text(
                          useQpcGlyphs
                              ? token.codeV2
                              : (token.isAyahEnd
                                  ? '﴿${toArabicDigits(token.aya)}﴾'
                                  : token.textUthmani),
                          textDirection: TextDirection.rtl,
                          textHeightBehavior: const TextHeightBehavior(
                            applyHeightToFirstAscent: true,
                            applyHeightToLastDescent: true,
                          ),
                          style: TextStyle(
                            fontFamily: fontFamily,
                            fontSize: fontSize,
                            height: useQpcGlyphs ? 1.85 : 1.95,
                            color: token.isAyahEnd ? verseEndColor : inkColor,
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 12),
          ],
        ],
      ),
    );
  }
}

class _OfflineMushafFontsDialog extends StatefulWidget {
  const _OfflineMushafFontsDialog({
    required this.fontService,
    required this.initialCached,
    required this.onFinished,
  });

  final MushafFontService fontService;
  final int initialCached;
  final VoidCallback onFinished;

  @override
  State<_OfflineMushafFontsDialog> createState() =>
      _OfflineMushafFontsDialogState();
}

class _OfflineMushafFontsDialogState extends State<_OfflineMushafFontsDialog> {
  late int _cached = widget.initialCached;
  bool _downloading = false;
  bool _cancelled = false;
  int _progressDone = 0;

  Future<void> _startDownload() async {
    setState(() {
      _downloading = true;
      _cancelled = false;
      _progressDone = 0;
    });
    final totalCached = await widget.fontService.downloadAllPages(
      onProgress: (done, _) {
        if (mounted) {
          setState(() => _progressDone = done);
        }
      },
      isCancelled: () => _cancelled || !mounted,
    );
    if (!mounted) return;
    setState(() {
      _cached = totalCached;
      _downloading = false;
    });
    widget.onFinished();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('خطوط مصحف المدينة (٦٠٤ صفحة)'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'المحفوظ محلياً حالياً: ${toArabicDigits(_cached)} من ٦٠٤ صفحة.',
            style: const TextStyle(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 8),
          const Text(
            'يتم تحميل خط كل صفحة تلقائياً عند فتحها، ويمكنك تحميل جميع خطوط المصحف الآن (~٣٥ ميجابايت) للقراءة الكاملة بدون إنترنت.',
            style: TextStyle(fontSize: 13),
          ),
          if (_downloading) ...[
            const SizedBox(height: 16),
            LinearProgressIndicator(value: _progressDone / 604),
            const SizedBox(height: 6),
            Text(
              'جاري التحميل: ${toArabicDigits(_progressDone)} / ٦٠٤',
              style: const TextStyle(fontSize: 12),
            ),
          ],
        ],
      ),
      actions: [
        TextButton(
          onPressed: () {
            _cancelled = true;
            Navigator.of(context).pop();
          },
          child: Text(_downloading ? 'إلغاء' : 'إغلاق'),
        ),
        if (!_downloading && _cached < 604)
          FilledButton(
            onPressed: _startDownload,
            child: const Text('تحميل الكل'),
          ),
      ],
    );
  }
}
