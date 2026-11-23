import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_colors.dart';
import '../audio/audio_models.dart';
import '../audio/audio_providers.dart';
import '../audio/read_along_controls.dart';
import 'quran_models.dart';
import 'quran_providers.dart';
import 'tafsir_sheet.dart';
import 'widgets/surah_header_banner.dart';

/// Verse-by-verse Uthmani Quran reader with Al-Tafsir al-Muyassar sheet,
/// font scaling, bookmarks, night-paper mode, and seamless Mushaf switching.
class VerseListReader extends ConsumerStatefulWidget {
  const VerseListReader({
    super.key,
    required this.initialSura,
    this.initialAya = 1,
    required this.onSwitchToMushaf,
  });

  final int initialSura;
  final int initialAya;
  final void Function(int sura, int aya, int page) onSwitchToMushaf;

  @override
  ConsumerState<VerseListReader> createState() => _VerseListReaderState();
}

class _VerseListReaderState extends ConsumerState<VerseListReader> {
  late int _currentSura = widget.initialSura.clamp(1, 114);
  late int _highlightedAya = widget.initialAya.clamp(1, 286);
  final ScrollController _scrollController = ScrollController();
  final GlobalKey _targetAyaKey = GlobalKey();
  bool _scrolledToInitial = false;

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  void _openSurah(int nextSura, {int aya = 1}) {
    setState(() {
      _currentSura = nextSura.clamp(1, 114);
      _highlightedAya = aya;
      _scrolledToInitial = aya <= 1;
    });
    if (aya <= 1 && _scrollController.hasClients) {
      _scrollController.jumpTo(0);
    }
    unawaited(_persistLastRead(_currentSura, aya));
  }

  Future<void> _persistLastRead(int sura, int aya) async {
    final repo = ref.read(quranRepositoryProvider);
    final ayahItem = await repo.getAyah(sura, aya);
    if (!mounted || ayahItem == null) return;
    await ref.read(lastReadProvider.notifier).savePosition(
          sura: sura,
          aya: aya,
          page: ayahItem.page,
          mode: QuranReadingMode.verseList,
          suraName: ayahItem.suraName,
        );
  }

  void _scheduleScrollToTarget() {
    if (_scrolledToInitial || _highlightedAya <= 1) {
      _scrolledToInitial = true;
      return;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final targetCtx = _targetAyaKey.currentContext;
      if (targetCtx != null) {
        _scrolledToInitial = true;
        Scrollable.ensureVisible(
          targetCtx,
          duration: const Duration(milliseconds: 280),
          curve: Curves.easeOutCubic,
          alignment: 0.12,
        );
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final surahsAsync = ref.watch(surahListProvider);
    final ayahsAsync = ref.watch(surahAyahsProvider(_currentSura));
    final fontSize = ref.watch(quranFontSizeProvider);
    final nightOverride = ref.watch(mushafNightModeProvider);
    final bookmarks = ref.watch(quranBookmarksProvider);
    final keepScreenOn = ref.watch(keepScreenOnProvider);
    final audioSnap = ref.watch(audioSnapshotProvider).asData?.value;
    final activeRecitedAya =
        (audioSnap != null &&
                audioSnap.mode == AudioPlaybackMode.ayahReadAlong &&
                audioSnap.activeSura == _currentSura)
            ? audioSnap.activeAya
            : null;

    final isSystemDark = Theme.of(context).brightness == Brightness.dark;
    final darkPaper = nightOverride ?? isSystemDark;
    final paperBg =
        darkPaper ? AppColors.darkBackground : const Color(0xFFFDF8EE);
    final cardBg = darkPaper ? AppColors.darkSurface : const Color(0xFFFFFFFF);
    final inkColor =
        darkPaper ? const Color(0xFFF3EFE4) : const Color(0xFF191713);
    final barFg =
        darkPaper ? AppColors.darkTextPrimary : AppColors.lightTextPrimary;
    final barMuted =
        darkPaper ? AppColors.darkTextSecondary : AppColors.lightTextSecondary;
    final barAccent =
        darkPaper ? AppColors.goldBright : AppColors.emeraldPrimary;

    SurahInfo? currentSurah;
    surahsAsync.whenData((list) {
      if (_currentSura >= 1 && _currentSura <= list.length) {
        currentSurah = list[_currentSura - 1];
      }
    });

    final titleName =
        currentSurah != null ? 'سورة ${currentSurah!.name}' : 'القرآن الكريم';

    return Scaffold(
      backgroundColor: paperBg,
      appBar: AppBar(
        backgroundColor: paperBg,
        foregroundColor: barFg,
        iconTheme: IconThemeData(color: barFg),
        surfaceTintColor: Colors.transparent,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              titleName,
              style: TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.w800,
                color: barFg,
              ),
            ),
            if (currentSurah != null)
              Text(
                '${currentSurah!.revelationLabelAr} · ${toArabicDigits(currentSurah!.ayas)} آية',
                style: TextStyle(
                  fontSize: 11.5,
                  color: barMuted,
                ),
              ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'تصغير الخط (A-)',
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(minWidth: 34, minHeight: 36),
            onPressed: () =>
                ref.read(quranFontSizeProvider.notifier).step(-2.0),
            icon: Text(
              'A-',
              style: TextStyle(
                fontWeight: FontWeight.w800,
                fontSize: 13,
                color: barFg,
              ),
            ),
          ),
          IconButton(
            tooltip: 'تكبير الخط (A+)',
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(minWidth: 34, minHeight: 36),
            onPressed: () =>
                ref.read(quranFontSizeProvider.notifier).step(2.0),
            icon: Text(
              'A+',
              style: TextStyle(
                fontWeight: FontWeight.w800,
                fontSize: 14.5,
                color: barAccent,
              ),
            ),
          ),
          IconButton(
            tooltip: darkPaper ? 'الوضع النهاري الورقي' : 'الوضع الليلي',
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(minWidth: 36, minHeight: 36),
            onPressed: () => ref
                .read(mushafNightModeProvider.notifier)
                .toggleFromEffective(darkPaper),
            icon: Icon(
              darkPaper
                  ? Icons.light_mode_outlined
                  : Icons.dark_mode_outlined,
              size: 20,
              color: barFg,
            ),
          ),
          TextButton(
            style: TextButton.styleFrom(
              foregroundColor: barAccent,
              padding: const EdgeInsets.symmetric(horizontal: 6),
              minimumSize: const Size(44, 36),
            ),
            onPressed: () {
              final page = currentSurah?.startPage ?? 1;
              ayahsAsync.whenData((list) {
                final match = list.where((a) => a.aya == _highlightedAya);
                final target = match.isNotEmpty
                    ? match.first
                    : (list.isNotEmpty ? list.first : null);
                widget.onSwitchToMushaf(
                  _currentSura,
                  _highlightedAya,
                  target?.page ?? page,
                );
              });
            },
            child: const Text(
              'المصحف',
              style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
            ),
          ),
          PopupMenuButton<String>(
            tooltip: 'خيارات القراءة',
            onSelected: (value) {
              if (value == 'larger') {
                ref.read(quranFontSizeProvider.notifier).step(2.0);
              } else if (value == 'smaller') {
                ref.read(quranFontSizeProvider.notifier).step(-2.0);
              } else if (value == 'wakelock') {
                ref.read(keepScreenOnProvider.notifier).toggle();
              }
            },
            itemBuilder: (_) => [
              const PopupMenuItem(
                value: 'larger',
                child: Row(
                  children: [
                    Icon(Icons.text_increase_rounded, size: 19),
                    SizedBox(width: 10),
                    Text('تكبير الخط (A+)'),
                  ],
                ),
              ),
              const PopupMenuItem(
                value: 'smaller',
                child: Row(
                  children: [
                    Icon(Icons.text_decrease_rounded, size: 19),
                    SizedBox(width: 10),
                    Text('تصغير الخط (A-)'),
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
      ),
      body: ayahsAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (err, _) => Center(
          child: Text('تعذّر تحميل الآيات: $err'),
        ),
        data: (ayahs) {
          _scheduleScrollToTarget();
          return Column(
            children: [
              Expanded(
                child: SingleChildScrollView(
                  controller: _scrollController,
                  padding: const EdgeInsets.fromLTRB(14, 10, 14, 24),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      SurahHeaderBanner(
                        suraNumber: _currentSura,
                        suraName: currentSurah?.name ?? '',
                        revelationLabel: currentSurah?.revelationLabelAr,
                        ayahCount: currentSurah?.ayas,
                        nightPaperMode: darkPaper,
                      ),
                      if (_currentSura != 1 && _currentSura != 9) ...[
                        const SizedBox(height: 12),
                        BasmalaLine(nightPaperMode: darkPaper),
                      ],
                      const SizedBox(height: 14),
                      for (final ayah in ayahs)
                        Padding(
                          key: ayah.aya == _highlightedAya ? _targetAyaKey : null,
                          padding: const EdgeInsets.only(bottom: 10),
                          child: _VerseCard(
                            ayah: ayah,
                            fontSize: fontSize,
                            cardBg: cardBg,
                            inkColor: inkColor,
                            darkPaper: darkPaper,
                            isHighlighted: ayah.aya == (activeRecitedAya ?? _highlightedAya),
                            isBookmarked: bookmarks.any((b) => b.id == ayah.key),
                            onTap: () {
                              setState(() => _highlightedAya = ayah.aya);
                              unawaited(
                                ref.read(lastReadProvider.notifier).savePosition(
                                      sura: ayah.sura,
                                      aya: ayah.aya,
                                      page: ayah.page,
                                      mode: QuranReadingMode.verseList,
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
                        ),
                    ],
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                decoration: BoxDecoration(
                  color: darkPaper ? AppColors.darkSurface : Colors.white,
                  border: Border(
                    top: BorderSide(
                      color: Theme.of(context).colorScheme.outlineVariant,
                    ),
                  ),
                ),
                child: SafeArea(
                  top: false,
                  child: Row(
                    children: [
                      OutlinedButton.icon(
                        onPressed: _currentSura > 1
                            ? () => _openSurah(_currentSura - 1)
                            : null,
                        icon: const Icon(Icons.chevron_left_rounded, size: 18),
                        label: const Text('السورة السابقة'),
                      ),
                      const Spacer(),
                      IconButton(
                        tooltip: 'تلاوة السورة',
                        color: barAccent,
                        onPressed: () async {
                          final handler = ref.read(noorAudioHandlerProvider);
                          if (audioSnap?.mode == AudioPlaybackMode.ayahReadAlong &&
                              audioSnap?.isPlaying == true &&
                              audioSnap?.activeSura == _currentSura) {
                            await handler.pause();
                          } else {
                            await startAyahReadAlong(
                              context: context,
                              ref: ref,
                              sura: _currentSura,
                              aya: _highlightedAya,
                            );
                          }
                        },
                        icon: Icon(
                          (audioSnap?.mode == AudioPlaybackMode.ayahReadAlong &&
                                  audioSnap?.isPlaying == true &&
                                  audioSnap?.activeSura == _currentSura)
                              ? Icons.pause_circle_filled_rounded
                              : Icons.play_circle_filled_rounded,
                          size: 30,
                        ),
                      ),
                      const Spacer(),
                      FilledButton.tonalIcon(
                        onPressed: _currentSura < 114
                            ? () => _openSurah(_currentSura + 1)
                            : null,
                        icon: const Icon(Icons.chevron_right_rounded, size: 18),
                        label: const Text('السورة التالية'),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _VerseCard extends StatelessWidget {
  const _VerseCard({
    required this.ayah,
    required this.fontSize,
    required this.cardBg,
    required this.inkColor,
    required this.darkPaper,
    required this.isHighlighted,
    required this.isBookmarked,
    required this.onTap,
  });

  final AyahItem ayah;
  final double fontSize;
  final Color cardBg;
  final Color inkColor;
  final bool darkPaper;
  final bool isHighlighted;
  final bool isBookmarked;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final borderColor = isHighlighted
        ? AppColors.goldPrimary
        : (darkPaper
            ? AppColors.darkBorder
            : const Color(0xFFE7DFCF));

    return Material(
      color: isHighlighted
          ? AppColors.goldPrimary.withValues(alpha: darkPaper ? 0.12 : 0.08)
          : cardBg,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Container(
          padding: const EdgeInsets.fromLTRB(14, 14, 14, 12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: borderColor,
              width: isHighlighted ? 1.5 : 1,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 9,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.emeraldPrimary.withValues(
                        alpha: darkPaper ? 0.35 : 0.1,
                      ),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(
                      'آية ${toArabicDigits(ayah.aya)}',
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                        color: darkPaper
                            ? AppColors.goldBright
                            : AppColors.emeraldPrimary,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    'ص ${toArabicDigits(ayah.page)} · ج ${toArabicDigits(ayah.juz)}',
                    style: TextStyle(
                      fontSize: 11,
                      color: darkPaper
                          ? AppColors.darkTextSecondary
                          : AppColors.lightTextSecondary,
                    ),
                  ),
                  if (ayah.hasSajda) ...[
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 7,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.goldPrimary.withValues(alpha: 0.18),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: const Text(
                        'سجدة ۩',
                        style: TextStyle(
                          fontSize: 10.5,
                          fontWeight: FontWeight.w700,
                          color: AppColors.goldPrimary,
                        ),
                      ),
                    ),
                  ],
                  const Spacer(),
                  if (isBookmarked)
                    const Icon(
                      Icons.bookmark_rounded,
                      size: 18,
                      color: AppColors.goldPrimary,
                    ),
                  const SizedBox(width: 4),
                  Icon(
                    Icons.menu_book_outlined,
                    size: 16,
                    color: darkPaper
                        ? AppColors.darkTextSecondary
                        : AppColors.lightTextSecondary,
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Text(
                ayah.bodyWithoutLeadingBasmala,
                textDirection: TextDirection.rtl,
                textAlign: TextAlign.justify,
                style: TextStyle(
                  fontFamily: 'Amiri',
                  fontSize: fontSize,
                  height: 1.9,
                  color: inkColor,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
