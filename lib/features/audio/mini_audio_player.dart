import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/router.dart';
import '../../core/theme/app_colors.dart';
import '../quran/quran_models.dart';
import 'audio_models.dart';
import 'audio_providers.dart';

/// Persistent sleek mini-player bar shown directly above the bottom navigation
/// bar whenever full-surah or read-along audio is active.
class MiniAudioPlayer extends ConsumerWidget {
  const MiniAudioPlayer({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final snap = ref.watch(audioSnapshotProvider).asData?.value;
    if (snap == null || !snap.isActive) return const SizedBox.shrink();

    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final bgColor = isDark ? AppColors.emeraldDeep : AppColors.emeraldPrimary;

    final progress = (snap.duration.inMilliseconds > 0)
        ? (snap.position.inMilliseconds / snap.duration.inMilliseconds)
            .clamp(0.0, 1.0)
        : 0.0;

    final title = snap.mode == AudioPlaybackMode.ayahReadAlong &&
            snap.activeAya != null
        ? 'سورة ${snap.activeSuraName} · آية ${toArabicDigits(snap.activeAya!)}'
        : 'سورة ${snap.activeSuraName}';

    return Material(
      color: bgColor,
      elevation: 6,
      child: InkWell(
        onTap: () => context.push(AppRoutes.audioPlayer),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            LinearProgressIndicator(
              value: snap.isBuffering ? null : progress,
              minHeight: 2.5,
              backgroundColor: Colors.white.withValues(alpha: 0.14),
              color: AppColors.goldBright,
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
              child: Row(
                children: [
                  Container(
                    width: 36,
                    height: 36,
                    decoration: BoxDecoration(
                      color: AppColors.goldPrimary.withValues(alpha: 0.2),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: const Icon(
                      Icons.graphic_eq_rounded,
                      color: AppColors.goldBright,
                      size: 20,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 13.5,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        Text(
                          snap.activeReciterName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: Colors.white.withValues(alpha: 0.78),
                            fontSize: 11.5,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: snap.isPlaying ? 'إيقاف مؤقت' : 'تشغيل',
                    color: AppColors.goldBright,
                    onPressed: () {
                      final handler = ref.read(noorAudioHandlerProvider);
                      if (snap.isPlaying) {
                        handler.pause();
                      } else {
                        handler.play();
                      }
                    },
                    icon: Icon(
                      snap.isPlaying
                          ? Icons.pause_circle_filled_rounded
                          : Icons.play_circle_filled_rounded,
                      size: 30,
                    ),
                  ),
                  IconButton(
                    tooltip: 'إغلاق المشغل',
                    color: Colors.white.withValues(alpha: 0.75),
                    onPressed: () =>
                        ref.read(noorAudioHandlerProvider).stop(),
                    icon: const Icon(Icons.close_rounded, size: 20),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
