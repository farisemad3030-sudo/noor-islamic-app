import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/router.dart';
import '../../core/theme/app_colors.dart';
import '../quran/quran_models.dart';
import '../quran/quran_providers.dart';
import 'audio_models.dart';
import 'audio_providers.dart';

/// Displays a single `mp3quran.net` reciter's moshafs/riwayat, offline storage,
/// whole-mushaf download/pause/delete, and per-surah play/download actions.
class ReciterDetailScreen extends ConsumerStatefulWidget {
  const ReciterDetailScreen({
    super.key,
    required this.reciterId,
  });

  final int reciterId;

  @override
  ConsumerState<ReciterDetailScreen> createState() =>
      _ReciterDetailScreenState();
}

class _ReciterDetailScreenState extends ConsumerState<ReciterDetailScreen> {
  int _selectedMoshafIndex = 0;
  Set<int> _downloadedSurahs = const {};
  int _reciterBytes = 0;
  final TextEditingController _surahSearchController = TextEditingController();
  String _surahQuery = '';

  @override
  void dispose() {
    _surahSearchController.dispose();
    super.dispose();
  }

  /// Normalizes Arabic-Indic digits (`٠..٩`) to Western ASCII (`0..9`) so users
  /// can search by surah number in either keyboard layout (`18` or `١٨`).
  static String _normalizeDigits(String input) {
    const arabicDigits = '٠١٢٣٤٥٦٧٨٩';
    final buf = StringBuffer();
    for (var i = 0; i < input.length; i++) {
      final idx = arabicDigits.indexOf(input[i]);
      buf.write(idx >= 0 ? idx.toString() : input[i]);
    }
    return buf.toString();
  }

  List<int> _filterSurahs(List<int> surahList, Map<int, SurahInfo> surahMap) {
    final trimmed = _surahQuery.trim();
    if (trimmed.isEmpty) return surahList;
    final normQuery = normalizeArabicSearchText(trimmed);
    final digitQuery = _normalizeDigits(trimmed);
    return surahList.where((suraNum) {
      if (suraNum.toString() == digitQuery ||
          suraNum.toString().contains(digitQuery)) {
        return true;
      }
      final info = surahMap[suraNum];
      if (info == null) return false;
      final normName = normalizeArabicSearchText(info.name);
      final normFull = normalizeArabicSearchText('سورة ${info.name}');
      return normName.contains(normQuery) ||
          normFull.contains(normQuery) ||
          info.tname.toLowerCase().contains(trimmed.toLowerCase());
    }).toList(growable: false);
  }

  Future<void> _refreshOfflineStatus(int reciterId, int moshafId) async {
    final dl = ref.read(audioDownloadServiceProvider);
    final downloaded = await dl.getDownloadedSurahs(reciterId, moshafId);
    final bytes = await dl.getSurahReciterBytes(reciterId, moshafId);
    if (!mounted) return;
    setState(() {
      _downloadedSurahs = downloaded;
      _reciterBytes = bytes;
    });
  }

  @override
  Widget build(BuildContext context) {
    final recitersAsync = ref.watch(mp3QuranRecitersProvider);
    final surahsAsync = ref.watch(surahListProvider);
    final snap = ref.watch(audioSnapshotProvider).asData?.value ??
        const AudioPlayerSnapshot();
    final dlState = ref.watch(audioDownloadProgressProvider).asData?.value;
    final wifiOnly = ref.watch(wifiOnlyDownloadProvider);
    final favorites = ref.watch(favoriteRecitersProvider);
    final theme = Theme.of(context);

    return recitersAsync.when(
      loading: () => const Scaffold(
        body: Center(child: CircularProgressIndicator()),
      ),
      error: (e, _) => Scaffold(
        appBar: AppBar(title: const Text('القارئ')),
        body: Center(child: Text('تعذّر التحميل: $e')),
      ),
      data: (reciters) {
        final match = reciters.where((r) => r.id == widget.reciterId);
        if (match.isEmpty) {
          return Scaffold(
            appBar: AppBar(title: const Text('القارئ')),
            body: const Center(child: Text('لم يتم العثور على القارئ.')),
          );
        }
        final reciter = match.first;
        final safeIdx =
            _selectedMoshafIndex.clamp(0, reciter.moshafs.length - 1);
        final moshaf = reciter.moshafs[safeIdx];
        final isFav = favorites.contains(reciter.id);
        final taskId = 'surah_${reciter.id}_${moshaf.id}';
        final isThisReciterDownloading =
            dlState != null && dlState.taskId == taskId;

        ref.listen<AsyncValue<AudioDownloadState?>>(audioDownloadProgressProvider,
            (prev, next) {
          final prevState = prev?.asData?.value;
          final nextState = next.asData?.value;
          if ((prevState != null && nextState == null) ||
              (prevState?.completedItems != nextState?.completedItems)) {
            unawaited(_refreshOfflineStatus(reciter.id, moshaf.id));
          }
        });

        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (_downloadedSurahs.isEmpty && _reciterBytes == 0) {
            unawaited(_refreshOfflineStatus(reciter.id, moshaf.id));
          }
        });

        final cachedMb = (_reciterBytes / (1024 * 1024)).toStringAsFixed(1);

        return Scaffold(
          appBar: AppBar(
            title: Text(reciter.name),
            actions: [
              IconButton(
                tooltip: isFav ? 'إزالة من المفضلة' : 'إضافة للمفضلة',
                onPressed: () => ref
                    .read(favoriteRecitersProvider.notifier)
                    .toggle(reciter.id),
                icon: Icon(
                  isFav
                      ? Icons.favorite_rounded
                      : Icons.favorite_border_rounded,
                  color: isFav ? AppColors.goldPrimary : null,
                ),
              ),
            ],
          ),
          body: surahsAsync.when(
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (e, _) => Center(child: Text('تعذّر تحميل السور: $e')),
            data: (allSurahs) {
              final surahMap = {for (final s in allSurahs) s.idx: s};

              return Column(
                children: [
                  // Reciter Header + Moshaf Picker + Whole Mushaf Download
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
                    child: Card(
                      child: Padding(
                        padding: const EdgeInsets.all(14),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            if (reciter.moshafs.length > 1) ...[
                              SingleChildScrollView(
                                scrollDirection: Axis.horizontal,
                                child: Row(
                                  children: [
                                    for (var i = 0;
                                        i < reciter.moshafs.length;
                                        i++) ...[
                                      ChoiceChip(
                                        label: Text(reciter.moshafs[i].name),
                                        selected: i == safeIdx,
                                        onSelected: (_) {
                                          setState(() {
                                            _selectedMoshafIndex = i;
                                            _downloadedSurahs = const {};
                                            _reciterBytes = 0;
                                          });
                                          unawaited(
                                            _refreshOfflineStatus(
                                              reciter.id,
                                              reciter.moshafs[i].id,
                                            ),
                                          );
                                        },
                                      ),
                                      const SizedBox(width: 8),
                                    ],
                                  ],
                                ),
                              ),
                              const SizedBox(height: 10),
                            ] else
                              Text(
                                moshaf.name,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w800,
                                  fontSize: 14,
                                ),
                              ),
                            const SizedBox(height: 4),
                            Text(
                              '${toArabicDigits(moshaf.surahList.length)} سورة · المحمّل: ${toArabicDigits(_downloadedSurahs.length)} سورة ($cachedMb ميجا)',
                              style: TextStyle(
                                fontSize: 12,
                                color: theme.colorScheme.onSurfaceVariant,
                              ),
                            ),
                            if (isThisReciterDownloading) ...[
                              const SizedBox(height: 10),
                              LinearProgressIndicator(
                                value: dlState.overallProgress,
                              ),
                              const SizedBox(height: 6),
                              Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      dlState.isPaused
                                          ? 'متوقف مؤقتاً (${toArabicDigits(dlState.completedItems)}/${toArabicDigits(dlState.totalItems)})'
                                          : '${dlState.label} (${toArabicDigits(dlState.completedItems)}/${toArabicDigits(dlState.totalItems)})',
                                      style: const TextStyle(fontSize: 12),
                                    ),
                                  ),
                                  if (dlState.isPaused)
                                    TextButton(
                                      onPressed: () async {
                                        final remaining = moshaf.surahList
                                            .where(
                                              (s) =>
                                                  !_downloadedSurahs.contains(s),
                                            )
                                            .toList(growable: false);
                                        await ref
                                            .read(audioDownloadServiceProvider)
                                            .downloadFullSurahs(
                                              reciter: reciter,
                                              moshaf: moshaf,
                                              surahs: remaining,
                                              label: 'استئناف ${reciter.name}',
                                              wifiOnly: wifiOnly,
                                            );
                                        await _refreshOfflineStatus(
                                          reciter.id,
                                          moshaf.id,
                                        );
                                      },
                                      child: const Text('استئناف'),
                                    )
                                  else
                                    TextButton(
                                      onPressed: () => ref
                                          .read(audioDownloadServiceProvider)
                                          .pauseActiveDownload(),
                                      child: const Text('إيقاف مؤقت'),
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
                              Wrap(
                                spacing: 8,
                                runSpacing: 8,
                                children: [
                                  FilledButton.icon(
                                    onPressed: () async {
                                      final err = await ref
                                          .read(noorAudioHandlerProvider)
                                          .playFullSurah(
                                            reciter: reciter,
                                            moshaf: moshaf,
                                            allSurahs: allSurahs,
                                            initialSura: moshaf.surahList.first,
                                            wifiOnly: wifiOnly,
                                          );
                                      if (!context.mounted) return;
                                      if (err != null) {
                                        ScaffoldMessenger.of(context)
                                            .showSnackBar(
                                          SnackBar(content: Text(err)),
                                        );
                                      } else {
                                        context.push(AppRoutes.audioPlayer);
                                      }
                                    },
                                    icon: const Icon(Icons.play_arrow_rounded),
                                    label: const Text('تشغيل الكل'),
                                  ),
                                  OutlinedButton.icon(
                                    onPressed: () async {
                                      final missing = moshaf.surahList
                                          .where(
                                            (s) =>
                                                !_downloadedSurahs.contains(s),
                                          )
                                          .toList(growable: false);
                                      if (missing.isEmpty) {
                                        ScaffoldMessenger.of(context)
                                            .showSnackBar(
                                          const SnackBar(
                                            content: Text(
                                              'جميع السور محمّلة بالفعل لهذا القارئ.',
                                            ),
                                          ),
                                        );
                                        return;
                                      }
                                      final err = await ref
                                          .read(audioDownloadServiceProvider)
                                          .downloadFullSurahs(
                                            reciter: reciter,
                                            moshaf: moshaf,
                                            surahs: missing,
                                            label: 'المصحف — ${reciter.name}',
                                            wifiOnly: wifiOnly,
                                            requiredFreeMb:
                                                moshaf.approxMushafMb,
                                          );
                                      await _refreshOfflineStatus(
                                        reciter.id,
                                        moshaf.id,
                                      );
                                      if (err != null && context.mounted) {
                                        ScaffoldMessenger.of(context)
                                            .showSnackBar(
                                          SnackBar(content: Text(err)),
                                        );
                                      }
                                    },
                                    icon: const Icon(Icons.download_rounded),
                                    label: Text(
                                      'تحميل المصحف (~${toArabicDigits(moshaf.approxMushafMb)} ميجا)',
                                    ),
                                  ),
                                  if (_downloadedSurahs.isNotEmpty)
                                    TextButton.icon(
                                      onPressed: () async {
                                        await ref
                                            .read(audioDownloadServiceProvider)
                                            .deleteSurahReciter(
                                              reciter.id,
                                              moshaf.id,
                                            );
                                        await _refreshOfflineStatus(
                                          reciter.id,
                                          moshaf.id,
                                        );
                                      },
                                      icon: const Icon(
                                        Icons.delete_outline,
                                        color: AppColors.danger,
                                      ),
                                      label: const Text(
                                        'حذف المحمّل',
                                        style:
                                            TextStyle(color: AppColors.danger),
                                      ),
                                    ),
                                ],
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                  ),
                  // Surah Search Bar
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                    child: TextField(
                      controller: _surahSearchController,
                      textDirection: TextDirection.rtl,
                      decoration: InputDecoration(
                        hintText: 'ابحث باسم السورة أو رقمها (مثلاً: الكهف، ١٨)',
                        prefixIcon: const Icon(Icons.search_rounded),
                        suffixIcon: _surahQuery.isNotEmpty
                            ? IconButton(
                                tooltip: 'مسح البحث',
                                onPressed: () {
                                  _surahSearchController.clear();
                                  setState(() => _surahQuery = '');
                                },
                                icon: const Icon(Icons.close_rounded),
                              )
                            : null,
                        isDense: true,
                        filled: true,
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(14),
                          borderSide: BorderSide.none,
                        ),
                      ),
                      onChanged: (val) => setState(() => _surahQuery = val),
                    ),
                  ),
                  // Surah List
                  Expanded(
                    child: Builder(
                      builder: (context) {
                        final filteredSurahs =
                            _filterSurahs(moshaf.surahList, surahMap);
                        if (filteredSurahs.isEmpty) {
                          return Center(
                            child: Text(
                              'لا توجد سورة مطابقة لـ "$_surahQuery"',
                              style: TextStyle(
                                color: theme.colorScheme.onSurfaceVariant,
                                fontSize: 14,
                              ),
                            ),
                          );
                        }
                        return ListView.separated(
                          padding: const EdgeInsets.fromLTRB(16, 2, 16, 24),
                          itemCount: filteredSurahs.length,
                          separatorBuilder: (_, _) => const SizedBox(height: 6),
                          itemBuilder: (context, idx) {
                            final suraNum = filteredSurahs[idx];
                        final info = surahMap[suraNum];
                        final suraName = info?.name ?? 'سورة $suraNum';
                        final isDownloaded =
                            _downloadedSurahs.contains(suraNum);
                        final isPlayingThis =
                            snap.mode == AudioPlaybackMode.fullSurah &&
                                snap.activeReciterId == reciter.id &&
                                snap.activeMoshafId == moshaf.id &&
                                snap.activeSura == suraNum;

                        return Card(
                          color: isPlayingThis
                              ? theme.colorScheme.primaryContainer
                                  .withValues(alpha: 0.45)
                              : null,
                          child: ListTile(
                            leading: CircleAvatar(
                              backgroundColor: isPlayingThis
                                  ? AppColors.goldPrimary
                                  : theme.colorScheme.primaryContainer,
                              foregroundColor: isPlayingThis
                                  ? AppColors.emeraldDeep
                                  : theme.colorScheme.onPrimaryContainer,
                              child: Text(
                                toArabicDigits(suraNum),
                                style: const TextStyle(
                                  fontWeight: FontWeight.w800,
                                  fontSize: 13,
                                ),
                              ),
                            ),
                            title: Text(
                              'سورة $suraName',
                              style: const TextStyle(fontWeight: FontWeight.w800),
                            ),
                            subtitle: Text(
                              isDownloaded
                                  ? 'محفوظة للاستماع بدون إنترنت'
                                  : (info != null
                                      ? '${info.revelationLabelAr} · ${toArabicDigits(info.ayas)} آية'
                                      : ''),
                              style: TextStyle(
                                fontSize: 12,
                                color: isDownloaded
                                    ? AppColors.success
                                    : theme.colorScheme.onSurfaceVariant,
                              ),
                            ),
                            trailing: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                if (isDownloaded)
                                  IconButton(
                                    tooltip: 'حذف السورة المحمّلة',
                                    onPressed: () async {
                                      await ref
                                          .read(audioDownloadServiceProvider)
                                          .deleteSurahFile(
                                            reciter.id,
                                            moshaf.id,
                                            suraNum,
                                          );
                                      await _refreshOfflineStatus(
                                        reciter.id,
                                        moshaf.id,
                                      );
                                    },
                                    icon: const Icon(
                                      Icons.download_done_rounded,
                                      color: AppColors.success,
                                    ),
                                  )
                                else
                                  IconButton(
                                    tooltip: 'تحميل السورة',
                                    onPressed: () async {
                                      final err = await ref
                                          .read(audioDownloadServiceProvider)
                                          .downloadFullSurahs(
                                            reciter: reciter,
                                            moshaf: moshaf,
                                            surahs: [suraNum],
                                            label: 'سورة $suraName',
                                            wifiOnly: wifiOnly,
                                          );
                                      await _refreshOfflineStatus(
                                        reciter.id,
                                        moshaf.id,
                                      );
                                      if (err != null && context.mounted) {
                                        ScaffoldMessenger.of(context)
                                            .showSnackBar(
                                          SnackBar(content: Text(err)),
                                        );
                                      }
                                    },
                                    icon: const Icon(Icons.download_outlined),
                                  ),
                                IconButton(
                                  tooltip: 'تشغيل',
                                  color: theme.colorScheme.primary,
                                  onPressed: () async {
                                    final handler =
                                        ref.read(noorAudioHandlerProvider);
                                    if (isPlayingThis && snap.isPlaying) {
                                      await handler.pause();
                                      return;
                                    }
                                    final err = await handler.playFullSurah(
                                      reciter: reciter,
                                      moshaf: moshaf,
                                      allSurahs: allSurahs,
                                      initialSura: suraNum,
                                      wifiOnly: wifiOnly,
                                    );
                                    if (!context.mounted) return;
                                    if (err != null) {
                                      ScaffoldMessenger.of(context)
                                          .showSnackBar(
                                        SnackBar(content: Text(err)),
                                      );
                                    } else {
                                      context.push(AppRoutes.audioPlayer);
                                    }
                                  },
                                  icon: Icon(
                                    isPlayingThis && snap.isPlaying
                                        ? Icons.pause_circle_filled_rounded
                                        : Icons.play_circle_filled_rounded,
                                    size: 30,
                                  ),
                                ),
                              ],
                            ),
                            onTap: () async {
                              final err = await ref
                                  .read(noorAudioHandlerProvider)
                                  .playFullSurah(
                                    reciter: reciter,
                                    moshaf: moshaf,
                                    allSurahs: allSurahs,
                                    initialSura: suraNum,
                                    wifiOnly: wifiOnly,
                                  );
                              if (!context.mounted) return;
                              if (err != null) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(content: Text(err)),
                                );
                              } else {
                                context.push(AppRoutes.audioPlayer);
                              }
                            },
                          ),
                        );
                          },
                        );
                      },
                    ),
                  ),
                ],
              );
            },
          ),
        );
      },
    );
  }
}
