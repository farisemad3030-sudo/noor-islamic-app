import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_colors.dart';
import '../quran/quran_models.dart';
import '../quran/quran_providers.dart';
import 'audio_models.dart';
import 'audio_providers.dart';

/// Helper to start §7.4.1 gapless ayah-by-ayah read-along from any `(sura, aya)`.
Future<void> startAyahReadAlong({
  required BuildContext context,
  required WidgetRef ref,
  required int sura,
  required int aya,
  int? pageNumber,
}) async {
  final reciters = await ref.read(ayahRecitersProvider.future);
  if (reciters.isEmpty) return;
  final selectedId = ref.read(selectedAyahReciterIdProvider);
  final reciter = reciters.firstWhere(
    (r) => r.id == selectedId,
    orElse: () => reciters.first,
  );

  final repeatConfig = ref.read(ayahRepeatConfigProvider);
  final downloadBeforePlay = ref.read(downloadBeforePlayProvider);
  final wifiOnly = ref.read(wifiOnlyDownloadProvider);
  final repo = ref.read(quranRepositoryProvider);

  // Build queue with accurate QPC V2 page numbers so Mushaf auto-turns cleanly.
  final List<AyahQueueItem> queue;
  if (repeatConfig.mode == AyahRepeatMode.page && pageNumber != null) {
    final pageData = await repo.getMushafPage(pageNumber);
    queue = pageData.ayahs
        .map(
          (a) => AyahQueueItem(
            sura: a.sura,
            aya: a.aya,
            page: pageNumber,
            suraName: a.suraName,
          ),
        )
        .toList(growable: false);
  } else {
    final surahAyahs = await repo.getSurahAyahs(sura);
    queue = surahAyahs
        .map(
          (a) => AyahQueueItem(
            sura: a.sura,
            aya: a.aya,
            page: a.page,
            suraName: a.suraName,
          ),
        )
        .toList(growable: false);
  }

  final err = await ref.read(noorAudioHandlerProvider).playAyahReadAlong(
        reciter: reciter,
        baseItems: queue,
        startSura: sura,
        startAya: aya,
        targetPage: pageNumber,
        repeatConfig: repeatConfig,
        downloadBeforePlay: downloadBeforePlay,
        wifiOnly: wifiOnly,
      );

  if (err != null && context.mounted) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(err)));
  }
}

/// Compact §7.4.1 read-along toolbar embedded inside `MushafPageReader`.
class MushafReadAlongToolbar extends ConsumerWidget {
  const MushafReadAlongToolbar({
    super.key,
    required this.currentPage,
    required this.firstSuraOnPage,
    required this.firstAyaOnPage,
    required this.primarySuraName,
    required this.darkPaper,
  });

  final int currentPage;
  final int firstSuraOnPage;
  final int firstAyaOnPage;
  final String primarySuraName;
  final bool darkPaper;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final toolbarAudio = ref.watch(
      audioSnapshotProvider.select((async) {
        final s = async.asData?.value ?? const AudioPlayerSnapshot();
        return (
          mode: s.mode,
          isPlaying: s.isPlaying,
          isBuffering: s.isBuffering,
          isPreparingDownload: s.isPreparingDownload,
          prepareStatusText: s.prepareStatusText,
          activePage: s.activePage,
          activeReciterName: s.activeReciterName,
        );
      }),
    );
    final recitersAsync = ref.watch(ayahRecitersProvider);
    final selectedId = ref.watch(selectedAyahReciterIdProvider);
    final repeatCfg = ref.watch(ayahRepeatConfigProvider);
    final dlAsync = ref.watch(audioDownloadProgressProvider);
    final dlState = dlAsync.asData?.value;

    final selectedReciter = recitersAsync.maybeWhen(
      data: (list) => list.isEmpty
          ? null
          : list.firstWhere(
              (r) => r.id == selectedId,
              orElse: () => list.first,
            ),
      orElse: () => null,
    );

    final isReadAlongActive =
        toolbarAudio.mode == AudioPlaybackMode.ayahReadAlong;
    final isPlaying = isReadAlongActive && toolbarAudio.isPlaying;
    final isBusy = isReadAlongActive &&
        (toolbarAudio.isBuffering || toolbarAudio.isPreparingDownload);
    final accent = darkPaper ? AppColors.goldBright : AppColors.emeraldPrimary;
    final fg =
        darkPaper ? AppColors.darkTextPrimary : AppColors.lightTextPrimary;

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (toolbarAudio.isPreparingDownload &&
            toolbarAudio.prepareStatusText != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 4),
            child: Text(
              toolbarAudio.prepareStatusText!,
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w700,
                color: accent,
              ),
            ),
          )
        else if (dlState != null && dlState.isRunning)
          Padding(
            padding: const EdgeInsets.only(bottom: 4),
            child: Row(
              children: [
                Expanded(
                  child: LinearProgressIndicator(
                    value: dlState.overallProgress,
                    minHeight: 3,
                    color: accent,
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  '${toArabicDigits(dlState.completedItems)}/${toArabicDigits(dlState.totalItems)}',
                  style: TextStyle(fontSize: 10.5, color: fg),
                ),
              ],
            ),
          ),
        Row(
          children: [
            // Play / Pause button
            FilledButton.tonalIcon(
              style: FilledButton.styleFrom(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                visualDensity: VisualDensity.compact,
                backgroundColor: accent.withValues(alpha: darkPaper ? 0.22 : 0.14),
                foregroundColor: accent,
              ),
              onPressed: () async {
                final handler = ref.read(noorAudioHandlerProvider);
                if (isPlaying) {
                  await handler.pause();
                } else if (isReadAlongActive &&
                    toolbarAudio.activePage == currentPage &&
                    selectedReciter != null &&
                    toolbarAudio.activeReciterName ==
                        selectedReciter.displayName) {
                  await handler.play();
                } else {
                  await startAyahReadAlong(
                    context: context,
                    ref: ref,
                    sura: firstSuraOnPage,
                    aya: firstAyaOnPage,
                    pageNumber: currentPage,
                  );
                }
              },
              icon: isBusy
                  ? SizedBox(
                      width: 15,
                      height: 15,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: accent,
                      ),
                    )
                  : Icon(
                      isPlaying ? Icons.pause_rounded : Icons.play_arrow_rounded,
                      size: 19,
                    ),
              label: Text(
                isPlaying ? 'إيقاف' : 'تلاوة',
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
            if (isReadAlongActive) ...[
              const SizedBox(width: 4),
              IconButton(
                tooltip: 'إنهاء التلاوة',
                visualDensity: VisualDensity.compact,
                color: fg,
                onPressed: () => ref.read(noorAudioHandlerProvider).stop(),
                icon: const Icon(Icons.stop_rounded, size: 19),
              ),
            ],
            const SizedBox(width: 6),
            // Reciter picker chip
            Expanded(
              child: InkWell(
                borderRadius: BorderRadius.circular(10),
                onTap: () => showAyahReciterPickerSheet(context, ref),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: accent.withValues(alpha: 0.08),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: accent.withValues(alpha: 0.25),
                    ),
                  ),
                  child: Row(
                    children: [
                      Icon(Icons.record_voice_over_outlined, size: 15, color: accent),
                      const SizedBox(width: 5),
                      Expanded(
                        child: Text(
                          selectedReciter?.nameAr ?? 'اختر القارئ',
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                            color: fg,
                          ),
                        ),
                      ),
                      Icon(Icons.arrow_drop_down_rounded, size: 18, color: fg),
                    ],
                  ),
                ),
              ),
            ),
            // Repeat button
            IconButton(
              tooltip: 'تكرار التلاوة (${repeatCfg.mode.labelAr})',
              visualDensity: VisualDensity.compact,
              onPressed: () => showAyahRepeatSheet(
                context: context,
                ref: ref,
                currentSura: firstSuraOnPage,
              ),
              icon: Icon(
                Icons.repeat_rounded,
                size: 20,
                color: repeatCfg.mode != AyahRepeatMode.off ? accent : fg,
              ),
            ),
            // Download button
            IconButton(
              tooltip: 'تحميل التلاوة للاستماع بدون إنترنت',
              visualDensity: VisualDensity.compact,
              onPressed: () => showAyahDownloadSheet(
                context: context,
                ref: ref,
                currentSura: firstSuraOnPage,
                suraName: primarySuraName,
              ),
              icon: Icon(
                Icons.download_for_offline_outlined,
                size: 20,
                color: (dlState?.isRunning == true) ? accent : fg,
              ),
            ),
          ],
        ),
      ],
    );
  }
}

Future<void> showAyahReciterPickerSheet(BuildContext context, WidgetRef ref) {
  final parentContext = context;
  final parentRef = ref;
  return showModalBottomSheet<void>(
    context: context,
    useSafeArea: true,
    showDragHandle: true,
    builder: (ctx) => Consumer(
      builder: (sheetContext, sheetRef, _) {
        final recitersAsync = sheetRef.watch(ayahRecitersProvider);
        final selectedId = sheetRef.watch(selectedAyahReciterIdProvider);
        return recitersAsync.when(
          loading: () => const SizedBox(
            height: 220,
            child: Center(child: CircularProgressIndicator()),
          ),
          error: (e, _) => Padding(
            padding: const EdgeInsets.all(20),
            child: Text('تعذّر تحميل قائمة القراء: $e'),
          ),
          data: (reciters) => Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Padding(
                padding: EdgeInsets.fromLTRB(16, 0, 16, 10),
                child: Row(
                  children: [
                    Icon(Icons.headphones_rounded, color: AppColors.goldPrimary),
                    SizedBox(width: 8),
                    Text(
                      'اختر قارئ التلاوة داخل المصحف',
                      style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
                    ),
                  ],
                ),
              ),
              Flexible(
                child: ListView.builder(
                  shrinkWrap: true,
                  itemCount: reciters.length,
                  itemBuilder: (context, i) {
                    final r = reciters[i];
                    final selected = r.id == selectedId;
                    return ListTile(
                      selected: selected,
                      leading: Icon(
                        selected
                            ? Icons.check_circle_rounded
                            : Icons.radio_button_unchecked_rounded,
                        color: selected ? AppColors.goldPrimary : null,
                      ),
                      title: Text(
                        r.nameAr,
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                      subtitle: Text(
                        '${r.styleAr} · ${toArabicDigits(r.bitrateKbps)} kbps · المصحف ~${toArabicDigits(r.approxMushafMb)} ميجا',
                        style: const TextStyle(fontSize: 12),
                      ),
                      onTap: () async {
                        final changed = r.id != selectedId;
                        await sheetRef
                            .read(selectedAyahReciterIdProvider.notifier)
                            .select(r.id);
                        if (sheetContext.mounted) {
                          Navigator.of(sheetContext).pop();
                        }
                        // If read-along is currently active, switch reciter live immediately
                        // from the exact same ayah without requiring Stop + Play.
                        if (changed) {
                          final snap =
                              parentRef.read(noorAudioHandlerProvider).snapshot;
                          if (snap.mode == AudioPlaybackMode.ayahReadAlong &&
                              snap.activeSura != null &&
                              snap.activeAya != null &&
                              parentContext.mounted) {
                            await startAyahReadAlong(
                              context: parentContext,
                              ref: parentRef,
                              sura: snap.activeSura!,
                              aya: snap.activeAya!,
                              pageNumber: snap.activePage,
                            );
                          }
                        }
                      },
                    );
                  },
                ),
              ),
            ],
          ),
        );
      },
    ),
  );
}

Future<void> showAyahRepeatSheet({
  required BuildContext context,
  required WidgetRef ref,
  required int currentSura,
}) async {
  final surahs = await ref.read(surahListProvider.future);
  final maxAya = (currentSura >= 1 && currentSura <= surahs.length)
      ? surahs[currentSura - 1].ayas
      : 7;
  if (!context.mounted) return;

  await showModalBottomSheet<void>(
    context: context,
    useSafeArea: true,
    showDragHandle: true,
    builder: (ctx) => _AyahRepeatSheetBody(maxAya: maxAya),
  );
}

class _AyahRepeatSheetBody extends ConsumerStatefulWidget {
  const _AyahRepeatSheetBody({required this.maxAya});

  final int maxAya;

  @override
  ConsumerState<_AyahRepeatSheetBody> createState() =>
      _AyahRepeatSheetBodyState();
}

class _AyahRepeatSheetBodyState extends ConsumerState<_AyahRepeatSheetBody> {
  late AyahRepeatConfig _cfg = ref.read(ayahRepeatConfigProvider);

  @override
  Widget build(BuildContext context) {
    final maxAya = widget.maxAya.clamp(1, 286);
    final startAya = _cfg.rangeStartAya.clamp(1, maxAya);
    final endAya = _cfg.rangeEndAya.clamp(startAya, maxAya);

    return Padding(
      padding: const EdgeInsets.fromLTRB(18, 4, 18, 20),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text(
            'تكرار التلاوة والحفظ',
            style: TextStyle(fontSize: 16.5, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final mode in AyahRepeatMode.values)
                ChoiceChip(
                  label: Text(mode.labelAr),
                  selected: _cfg.mode == mode,
                  onSelected: (_) {
                    setState(() => _cfg = _cfg.copyWith(mode: mode));
                  },
                ),
            ],
          ),
          if (_cfg.mode == AyahRepeatMode.ayahTimesN) ...[
            const SizedBox(height: 14),
            Row(
              children: [
                const Text('عدد مرات تكرار كل آية:'),
                const Spacer(),
                IconButton(
                  onPressed: _cfg.repeatCount > 2
                      ? () => setState(
                            () => _cfg = _cfg.copyWith(
                              repeatCount: _cfg.repeatCount - 1,
                            ),
                          )
                      : null,
                  icon: const Icon(Icons.remove_circle_outline),
                ),
                Text(
                  toArabicDigits(_cfg.repeatCount),
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                IconButton(
                  onPressed: _cfg.repeatCount < 20
                      ? () => setState(
                            () => _cfg = _cfg.copyWith(
                              repeatCount: _cfg.repeatCount + 1,
                            ),
                          )
                      : null,
                  icon: const Icon(Icons.add_circle_outline),
                ),
              ],
            ),
          ],
          if (_cfg.mode == AyahRepeatMode.customRange) ...[
            const SizedBox(height: 14),
            Text(
              'النطاق: من آية ${toArabicDigits(startAya)} إلى آية ${toArabicDigits(endAya)}',
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
            if (maxAya > 1)
              RangeSlider(
                values: RangeValues(startAya.toDouble(), endAya.toDouble()),
                min: 1,
                max: maxAya.toDouble(),
                divisions: maxAya - 1,
                labels: RangeLabels(
                  toArabicDigits(startAya),
                  toArabicDigits(endAya),
                ),
                onChanged: (v) {
                  setState(() {
                    _cfg = _cfg.copyWith(
                      rangeStartAya: v.start.round(),
                      rangeEndAya: v.end.round(),
                    );
                  });
                },
              ),
          ],
          const SizedBox(height: 16),
          FilledButton(
            onPressed: () {
              ref.read(ayahRepeatConfigProvider.notifier).update(_cfg);
              Navigator.of(context).pop();
            },
            child: const Text('حفظ إعداد التكرار'),
          ),
        ],
      ),
    );
  }
}

Future<void> showAyahDownloadSheet({
  required BuildContext context,
  required WidgetRef ref,
  required int currentSura,
  required String suraName,
}) async {
  final reciters = await ref.read(ayahRecitersProvider.future);
  if (reciters.isEmpty || !context.mounted) return;
  final selectedId = ref.read(selectedAyahReciterIdProvider);
  final reciter = reciters.firstWhere(
    (r) => r.id == selectedId,
    orElse: () => reciters.first,
  );
  final surahs = await ref.read(surahListProvider.future);
  final ayahCount = (currentSura >= 1 && currentSura <= surahs.length)
      ? surahs[currentSura - 1].ayas
      : 7;
  final cachedBytes = await ref
      .read(audioDownloadServiceProvider)
      .getAyahReciterBytes(reciter.folder);
  if (!context.mounted) return;

  await showModalBottomSheet<void>(
    context: context,
    useSafeArea: true,
    showDragHandle: true,
    builder: (ctx) => Consumer(
      builder: (context, ref, _) {
        final downloadBeforePlay = ref.watch(downloadBeforePlayProvider);
        final wifiOnly = ref.watch(wifiOnlyDownloadProvider);
        final dlState = ref.watch(audioDownloadProgressProvider).asData?.value;
        final surahMb = reciter.estimateSurahMb(ayahCount).toStringAsFixed(1);
        final cachedMb = (cachedBytes / (1024 * 1024)).toStringAsFixed(1);

        return Padding(
          padding: const EdgeInsets.fromLTRB(18, 4, 18, 22),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'تحميل التلاوة — ${reciter.displayName}',
                style: const TextStyle(
                  fontSize: 15.5,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                'المحفوظ لهذا القارئ: $cachedMb ميجابايت',
                style: TextStyle(
                  fontSize: 12.5,
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 10),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('التحميل قبل التشغيل (بدون بث مباشر)'),
                subtitle: const Text(
                  'عند التفعيل يقوم التطبيق بتحميل الآيات أولاً ثم تشغيلها من الجهاز.',
                  style: TextStyle(fontSize: 12),
                ),
                value: downloadBeforePlay,
                onChanged: (v) =>
                    ref.read(downloadBeforePlayProvider.notifier).setEnabled(v),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('التحميل عبر Wi-Fi فقط'),
                value: wifiOnly,
                onChanged: (v) =>
                    ref.read(wifiOnlyDownloadProvider.notifier).setEnabled(v),
              ),
              if (dlState != null && dlState.isRunning) ...[
                const SizedBox(height: 8),
                LinearProgressIndicator(value: dlState.overallProgress),
                const SizedBox(height: 6),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        '${dlState.label} (${toArabicDigits(dlState.completedItems)}/${toArabicDigits(dlState.totalItems)})',
                        style: const TextStyle(fontSize: 12),
                      ),
                    ),
                    TextButton(
                      onPressed: () => ref
                          .read(audioDownloadServiceProvider)
                          .cancelActiveDownload(),
                      child: const Text('إلغاء'),
                    ),
                  ],
                ),
              ] else ...[
                const SizedBox(height: 10),
                FilledButton.icon(
                  onPressed: () async {
                    Navigator.of(context).pop();
                    final ayahs = List<(int, int)>.generate(
                      ayahCount,
                      (i) => (currentSura, i + 1),
                    );
                    final err = await ref
                        .read(audioDownloadServiceProvider)
                        .downloadAyahBatch(
                          reciter: reciter,
                          ayahs: ayahs,
                          label: 'سورة $suraName',
                          wifiOnly: wifiOnly,
                        );
                    if (err != null && context.mounted) {
                      ScaffoldMessenger.of(context)
                          .showSnackBar(SnackBar(content: Text(err)));
                    }
                  },
                  icon: const Icon(Icons.download_rounded),
                  label: Text('تحميل سورة $suraName (~$surahMb ميجابايت)'),
                ),
                const SizedBox(height: 8),
                OutlinedButton.icon(
                  onPressed: () async {
                    Navigator.of(context).pop();
                    final allAyahs = <(int, int)>[];
                    for (final s in surahs) {
                      for (var a = 1; a <= s.ayas; a++) {
                        allAyahs.add((s.idx, a));
                      }
                    }
                    final err = await ref
                        .read(audioDownloadServiceProvider)
                        .downloadAyahBatch(
                          reciter: reciter,
                          ayahs: allAyahs,
                          label: 'المصحف كاملاً — ${reciter.nameAr}',
                          wifiOnly: wifiOnly,
                          requiredFreeMb: reciter.approxMushafMb,
                        );
                    if (err != null && context.mounted) {
                      ScaffoldMessenger.of(context)
                          .showSnackBar(SnackBar(content: Text(err)));
                    }
                  },
                  icon: const Icon(Icons.library_music_outlined),
                  label: Text(
                    'تحميل المصحف كاملاً (~${toArabicDigits(reciter.approxMushafMb)} ميجابايت)',
                  ),
                ),
                if (cachedBytes > 0) ...[
                  const SizedBox(height: 6),
                  TextButton.icon(
                    onPressed: () async {
                      await ref
                          .read(audioDownloadServiceProvider)
                          .deleteAyahReciter(reciter.folder);
                      if (context.mounted) Navigator.of(context).pop();
                    },
                    icon: const Icon(Icons.delete_outline, color: AppColors.danger),
                    label: const Text(
                      'حذف ملفات هذا القارئ',
                      style: TextStyle(color: AppColors.danger),
                    ),
                  ),
                ],
              ],
            ],
          ),
        );
      },
    ),
  );
}
