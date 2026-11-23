import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_colors.dart';
import '../../core/widgets/islamic_pattern_painter.dart';
import '../quran/quran_models.dart';
import 'audio_models.dart';
import 'audio_providers.dart';

/// Full-screen Quran audio player supporting both full-surah (§7.5) and
/// read-along (§7.4.1) sessions with seek, speed (0.75–1.5x), repeat, and sleep timer.
class FullPlayerScreen extends ConsumerWidget {
  const FullPlayerScreen({super.key});

  String _formatDuration(Duration d) {
    final totalSec = d.inSeconds.clamp(0, 86400);
    final h = totalSec ~/ 3600;
    final m = (totalSec % 3600) ~/ 60;
    final s = totalSec % 60;
    final mm = m.toString().padLeft(2, '0');
    final ss = s.toString().padLeft(2, '0');
    if (h > 0) return '$h:$mm:$ss';
    return '$mm:$ss';
  }

  Future<void> _showSleepTimerSheet(BuildContext context, WidgetRef ref) {
    const presets = <(String, Duration?)>[
      ('إيقاف المؤقت', null),
      ('١٥ دقيقة', Duration(minutes: 15)),
      ('٣٠ دقيقة', Duration(minutes: 30)),
      ('٤٥ دقيقة', Duration(minutes: 45)),
      ('٦٠ دقيقة', Duration(minutes: 60)),
    ];
    return showModalBottomSheet<void>(
      context: context,
      useSafeArea: true,
      showDragHandle: true,
      builder: (ctx) => ListView(
        shrinkWrap: true,
        padding: const EdgeInsets.only(bottom: 16),
        children: [
          const Padding(
            padding: EdgeInsets.fromLTRB(18, 0, 18, 8),
            child: Text(
              'مؤقت النوم التلقائي',
              style: TextStyle(fontSize: 16.5, fontWeight: FontWeight.w800),
            ),
          ),
          for (final (label, dur) in presets)
            ListTile(
              leading: Icon(
                dur == null ? Icons.timer_off_outlined : Icons.bedtime_outlined,
                color: AppColors.goldPrimary,
              ),
              title: Text(label),
              onTap: () {
                ref.read(noorAudioHandlerProvider).setSleepTimer(dur);
                Navigator.of(ctx).pop();
              },
            ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final snap = ref.watch(audioSnapshotProvider).asData?.value ??
        const AudioPlayerSnapshot();
    final handler = ref.read(noorAudioHandlerProvider);

    final suraNum = (snap.activeSura ?? 1).clamp(1, 114);
    final ligatureCode = 'surah${suraNum.toString().padLeft(3, '0')}';
    final maxMs = snap.duration.inMilliseconds > 0
        ? snap.duration.inMilliseconds.toDouble()
        : 1.0;
    final curMs = snap.position.inMilliseconds
        .toDouble()
        .clamp(0.0, maxMs);
    final sleepRem = snap.sleepRemaining;

    return Scaffold(
      backgroundColor: AppColors.emeraldDeep,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        foregroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        title: Text(
          snap.mode == AudioPlaybackMode.ayahReadAlong
              ? 'التلاوة المتزامنة'
              : 'مشغّل التلاوة',
          style: const TextStyle(fontWeight: FontWeight.w800),
        ),
        actions: [
          if (sleepRem != null && sleepRem > Duration.zero)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10),
              child: Center(
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.goldPrimary.withValues(alpha: 0.2),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Text(
                    'نوم ${toArabicDigits(sleepRem.inMinutes + 1)} د',
                    style: const TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                      color: AppColors.goldBright,
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
      body: Stack(
        children: [
          Positioned.fill(
            child: RepaintBoundary(
              child: CustomPaint(
                painter: IslamicPatternPainter(
                  color: AppColors.goldBright.withValues(alpha: 0.06),
                ),
              ),
            ),
          ),
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(22, 16, 22, 24),
              child: Column(
                children: [
                  const Spacer(),
                  // Ornamental Surah Medallion
                  Container(
                    width: 220,
                    height: 220,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: const LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: [
                          AppColors.emeraldPrimary,
                          AppColors.emeraldMedium,
                        ],
                      ),
                      border: Border.all(
                        color: AppColors.goldBright.withValues(alpha: 0.65),
                        width: 2.2,
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.3),
                          blurRadius: 24,
                          offset: const Offset(0, 10),
                        ),
                      ],
                    ),
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          ligatureCode,
                          textDirection: TextDirection.ltr,
                          style: const TextStyle(
                            fontFamily: 'SurahNames',
                            fontSize: 64,
                            color: AppColors.goldBright,
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 26),
                  Text(
                    snap.activeSuraName.isNotEmpty
                        ? 'سورة ${snap.activeSuraName}${snap.mode == AudioPlaybackMode.ayahReadAlong && snap.activeAya != null ? ' · آية ${toArabicDigits(snap.activeAya!)}' : ''}'
                        : 'لم يتم اختيار تلاوة',
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.w800,
                      color: Colors.white,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    snap.activeReciterName.isNotEmpty
                        ? '${snap.activeReciterName}${snap.activeRiwayah.isNotEmpty ? ' · ${snap.activeRiwayah}' : ''}'
                        : 'اختر قارئاً وسورة لبدء الاستماع',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 13.5,
                      color: Colors.white.withValues(alpha: 0.78),
                    ),
                  ),
                  if (snap.errorMessage != null) ...[
                    const SizedBox(height: 10),
                    Text(
                      snap.errorMessage!,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        color: AppColors.goldBright,
                        fontSize: 12.5,
                      ),
                    ),
                  ],
                  const Spacer(),
                  // Seek bar
                  Directionality(
                    textDirection: TextDirection.ltr,
                    child: Column(
                      children: [
                        SliderTheme(
                          data: SliderTheme.of(context).copyWith(
                            activeTrackColor: AppColors.goldBright,
                            thumbColor: AppColors.goldBright,
                            inactiveTrackColor:
                                Colors.white.withValues(alpha: 0.2),
                          ),
                          child: Slider(
                            value: curMs,
                            min: 0,
                            max: maxMs,
                            onChanged: (v) {
                              handler.seek(Duration(milliseconds: v.round()));
                            },
                          ),
                        ),
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 14),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text(
                                _formatDuration(snap.position),
                                style: TextStyle(
                                  fontSize: 12,
                                  color: Colors.white.withValues(alpha: 0.8),
                                ),
                              ),
                              Text(
                                _formatDuration(snap.duration),
                                style: TextStyle(
                                  fontSize: 12,
                                  color: Colors.white.withValues(alpha: 0.8),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),
                  // Transport controls
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      IconButton(
                        tooltip: 'السابق',
                        color: Colors.white,
                        iconSize: 36,
                        onPressed: handler.skipToPrevious,
                        icon: const Icon(Icons.skip_next_rounded),
                      ),
                      const SizedBox(width: 18),
                      Container(
                        width: 72,
                        height: 72,
                        decoration: const BoxDecoration(
                          shape: BoxShape.circle,
                          color: AppColors.goldBright,
                        ),
                        child: snap.isBuffering
                            ? const Padding(
                                padding: EdgeInsets.all(20),
                                child: CircularProgressIndicator(
                                  strokeWidth: 3,
                                  color: AppColors.emeraldDeep,
                                ),
                              )
                            : IconButton(
                                tooltip: snap.isPlaying ? 'إيقاف مؤقت' : 'تشغيل',
                                iconSize: 40,
                                color: AppColors.emeraldDeep,
                                onPressed: () {
                                  if (snap.isPlaying) {
                                    handler.pause();
                                  } else {
                                    handler.play();
                                  }
                                },
                                icon: Icon(
                                  snap.isPlaying
                                      ? Icons.pause_rounded
                                      : Icons.play_arrow_rounded,
                                ),
                              ),
                      ),
                      const SizedBox(width: 18),
                      IconButton(
                        tooltip: 'التالي',
                        color: Colors.white,
                        iconSize: 36,
                        onPressed: handler.skipToNext,
                        icon: const Icon(Icons.skip_previous_rounded),
                      ),
                    ],
                  ),
                  const SizedBox(height: 24),
                  // Speed, Repeat, Sleep Timer row
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 10,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.08),
                      borderRadius: BorderRadius.circular(18),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceAround,
                      children: [
                        // Speed cycler: 0.75 -> 1.0 -> 1.25 -> 1.5
                        TextButton.icon(
                          style: TextButton.styleFrom(
                            foregroundColor: AppColors.goldBright,
                          ),
                          onPressed: () {
                            const steps = [0.75, 1.0, 1.25, 1.5];
                            final curIdx = steps.indexWhere(
                              (s) => (s - snap.speed).abs() < 0.05,
                            );
                            final next = steps[(curIdx + 1) % steps.length];
                            handler.setPlaybackSpeed(next);
                          },
                          icon: const Icon(Icons.speed_rounded, size: 19),
                          label: Text(
                            '${snap.speed.toStringAsFixed(snap.speed == 1.0 || snap.speed == 1.5 ? 1 : 2)}x',
                            style: const TextStyle(fontWeight: FontWeight.w800),
                          ),
                        ),
                        // Repeat cycler
                        TextButton.icon(
                          style: TextButton.styleFrom(
                            foregroundColor:
                                snap.surahRepeat == SurahRepeatMode.off
                                    ? Colors.white70
                                    : AppColors.goldBright,
                          ),
                          onPressed: () {
                            const modes = SurahRepeatMode.values;
                            final next = modes[(snap.surahRepeat.index + 1) %
                                modes.length];
                            handler.setSurahRepeatMode(next);
                          },
                          icon: Icon(
                            snap.surahRepeat == SurahRepeatMode.singleSurah
                                ? Icons.repeat_one_rounded
                                : Icons.repeat_rounded,
                            size: 19,
                          ),
                          label: Text(
                            snap.surahRepeat.labelAr,
                            style: const TextStyle(fontSize: 12),
                          ),
                        ),
                        // Sleep timer
                        TextButton.icon(
                          style: TextButton.styleFrom(
                            foregroundColor: sleepRem != null
                                ? AppColors.goldBright
                                : Colors.white70,
                          ),
                          onPressed: () => _showSleepTimerSheet(context, ref),
                          icon: const Icon(Icons.bedtime_outlined, size: 19),
                          label: const Text(
                            'مؤقت النوم',
                            style: TextStyle(fontSize: 12),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
