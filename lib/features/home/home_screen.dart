import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/l10n/app_strings.dart';
import '../../core/router.dart';
import '../../core/storage/theme_provider.dart';
import '../../core/theme/app_colors.dart';
import '../../core/widgets/islamic_pattern_painter.dart';
import '../extras/extras_providers.dart';
import '../prayer/prayer_models.dart';
import '../prayer/prayer_providers.dart';
import '../prayer/prayer_times_service.dart';
import '../quran/quran_models.dart';
import '../quran/quran_providers.dart';

class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key});

  static const _prayerIcons = <FardPrayer, IconData>{
    FardPrayer.fajr: Icons.wb_twilight_rounded,
    FardPrayer.dhuhr: Icons.wb_sunny_rounded,
    FardPrayer.asr: Icons.sunny_snowing,
    FardPrayer.maghrib: Icons.nights_stay_outlined,
    FardPrayer.isha: Icons.bedtime_rounded,
  };

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    // Keep Azkar & Salawat native alarms synced whenever Home opens
    ref.watch(azkarRemindersProvider);

    final settings = ref.watch(prayerSettingsProvider);
    final service = ref.watch(prayerTimesServiceProvider);
    final prayedSet = ref.watch(prayedTrackerProvider);
    final reminderAsync = ref.watch(reminderStatusProvider);
    final lastRead = ref.watch(lastReadProvider);
    final minuteNow = ref.watch(minuteClockProvider);
    final initialNext = service.resolveNextPrayer(minuteNow, settings);
    final isTransitionMinute =
        initialNext.time.year == minuteNow.year &&
        initialNext.time.month == minuteNow.month &&
        initialNext.time.day == minuteNow.day &&
        initialNext.time.hour == minuteNow.hour &&
        initialNext.time.minute == minuteNow.minute;
    final effectiveNow = isTransitionMinute
        ? (ref.watch(liveClockProvider).value ?? minuteNow)
        : minuteNow;

    final todaySchedule = service.computeDay(effectiveNow, settings);
    final nextInfo = isTransitionMinute
        ? service.resolveNextPrayer(effectiveNow, settings)
        : initialNext;
    final reminderHealthy = reminderAsync.value?.allHealthy ?? false;

    return Scaffold(
      appBar: AppBar(
        titleSpacing: 16,
        title: InkWell(
          onTap: () => context.push(AppRoutes.prayerSettings),
          borderRadius: BorderRadius.circular(12),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: AppColors.emeraldPrimary,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: AppColors.goldPrimary, width: 1.2),
                ),
                alignment: Alignment.center,
                child: const Icon(
                  Icons.mosque_rounded,
                  color: AppColors.goldBright,
                  size: 19,
                ),
              ),
              const SizedBox(width: 10),
              Flexible(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      AppStrings.appName,
                      style: TextStyle(fontSize: 19, fontWeight: FontWeight.w800),
                    ),
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.location_on_outlined,
                          size: 13,
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                        const SizedBox(width: 2),
                        Flexible(
                          child: Text(
                            '${settings.cityName}، ${settings.countryName}',
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w500,
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        actions: [
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: InkWell(
              onTap: () => context.push(AppRoutes.reminderCheck),
              borderRadius: BorderRadius.circular(24),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                decoration: BoxDecoration(
                  color: theme.colorScheme.surface,
                  borderRadius: BorderRadius.circular(24),
                  border: Border.all(color: theme.colorScheme.outline),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 8,
                      height: 8,
                      decoration: BoxDecoration(
                        color: reminderHealthy
                            ? AppColors.success
                            : AppColors.danger,
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 6),
                    Text(
                      AppStrings.reminderCheckTitle,
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                        color: theme.colorScheme.onSurface,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          IconButton(
            tooltip: AppStrings.toggleThemeTooltip,
            onPressed: () {
              final platformBrightness =
                  MediaQuery.platformBrightnessOf(context);
              ref
                  .read(themeModeProvider.notifier)
                  .toggleLightDark(platformBrightness);
            },
            icon: Icon(
              isDark ? Icons.light_mode_rounded : Icons.dark_mode_rounded,
            ),
          ),
          const SizedBox(width: 4),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
        children: [
          _NextPrayerHeroCard(
            schedule: todaySchedule,
            nextInfo: nextInfo,
            onTap: () => context.push(AppRoutes.prayerTimes),
          ),
          const SizedBox(height: 16),
          _TodayPrayersCard(
            schedule: todaySchedule,
            settings: settings,
            nextInfo: nextInfo,
            prayedSet: prayedSet,
            prayerIcons: _prayerIcons,
            onTogglePrayed: (prayer) {
              ref
                  .read(prayedTrackerProvider.notifier)
                  .toggle(todaySchedule.day, prayer);
            },
            onOpenDetails: () => context.push(AppRoutes.prayerTimes),
            onOpenSettings: () => context.push(AppRoutes.prayerSettings),
          ),
          const SizedBox(height: 16),
          _ContinueReadingCard(
            lastRead: lastRead,
            onOpenQuran: () => context.push(
              '/quran/read?mode=${lastRead.mode.key}&sura=${lastRead.sura}&aya=${lastRead.aya}&page=${lastRead.page}',
            ),
          ),
          const SizedBox(height: 18),
          Text(
            AppStrings.quickActionsTitle,
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 10),
          _QuickGrid(
            onQuranTap: () => context.go(AppRoutes.quran),
            onAzkarTap: () => context.go(AppRoutes.azkar),
            onQiblaTap: () => context.push(AppRoutes.qibla),
            onTasbeehTap: () => context.push(AppRoutes.tasbeeh),
            onNamesTap: () => context.push(AppRoutes.namesOfAllah),
            onTrackerTap: () => context.push(AppRoutes.prayerTracker),
          ),
        ],
      ),
    );
  }
}

class _NextPrayerHeroCard extends StatelessWidget {
  const _NextPrayerHeroCard({
    required this.schedule,
    required this.nextInfo,
    required this.onTap,
  });

  final DailyPrayerSchedule schedule;
  final NextPrayerInfo nextInfo;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final nextTimeFormatted =
        PrayerTimesService.formatClockTimeAr(nextInfo.time);

    return ClipRRect(
      borderRadius: BorderRadius.circular(22),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          child: Ink(
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                begin: AlignmentDirectional.topStart,
                end: AlignmentDirectional.bottomEnd,
                colors: [
                  AppColors.emeraldDeep,
                  AppColors.emeraldPrimary,
                  AppColors.emeraldMedium,
                ],
              ),
            ),
            child: Stack(
              children: [
                Positioned.fill(
                  child: RepaintBoundary(
                    child: CustomPaint(
                      painter: IslamicPatternPainter(
                        color: AppColors.goldBright.withValues(alpha: 0.08),
                      ),
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.all(20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: AppColors.goldPrimary.withValues(alpha: 0.2),
                              borderRadius: BorderRadius.circular(20),
                              border: Border.all(
                                color:
                                    AppColors.goldBright.withValues(alpha: 0.6),
                              ),
                            ),
                            child: Text(
                              schedule.hijriDateAr,
                              style: const TextStyle(
                                color: AppColors.goldBright,
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                          Flexible(
                            child: Text(
                              schedule.gregorianDateAr,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: Colors.white.withValues(alpha: 0.82),
                                fontSize: 12,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 18),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  AppStrings.nextPrayerLabel,
                                  style: TextStyle(
                                    color: Colors.white.withValues(alpha: 0.78),
                                    fontSize: 13,
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  '${nextInfo.prayer.titleAr}  $nextTimeFormatted',
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 23,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: [
                              Text(
                                AppStrings.remainingTimeLabel,
                                style: TextStyle(
                                  color: Colors.white.withValues(alpha: 0.75),
                                  fontSize: 11.5,
                                ),
                              ),
                              const SizedBox(height: 2),
                              _LiveCountdownText(targetTime: nextInfo.time),
                            ],
                          ),
                        ],
                      ),
                      const SizedBox(height: 14),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 5,
                            ),
                            decoration: BoxDecoration(
                              color: Colors.black.withValues(alpha: 0.22),
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: const Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  Icons.verified_user_outlined,
                                  size: 14,
                                  color: AppColors.goldBright,
                                ),
                                SizedBox(width: 6),
                                Text(
                                  AppStrings.offlineBadge,
                                  style: TextStyle(
                                    color: Color(0xFFD6EDE4),
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Text(
                            'الشروق ${PrayerTimesService.formatClockTimeAr(schedule.sunrise)}',
                            style: TextStyle(
                              color: Colors.white.withValues(alpha: 0.78),
                              fontSize: 11.5,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _TodayPrayersCard extends StatelessWidget {
  const _TodayPrayersCard({
    required this.schedule,
    required this.settings,
    required this.nextInfo,
    required this.prayedSet,
    required this.prayerIcons,
    required this.onTogglePrayed,
    required this.onOpenDetails,
    required this.onOpenSettings,
  });

  final DailyPrayerSchedule schedule;
  final PrayerSettings settings;
  final NextPrayerInfo nextInfo;
  final Set<String> prayedSet;
  final Map<FardPrayer, IconData> prayerIcons;
  final ValueChanged<FardPrayer> onTogglePrayed;
  final VoidCallback onOpenDetails;
  final VoidCallback onOpenSettings;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                InkWell(
                  onTap: onOpenDetails,
                  child: Row(
                    children: [
                      Text(
                        AppStrings.todayPrayersTitle,
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(width: 4),
                      Icon(
                        Icons.open_in_new_rounded,
                        size: 16,
                        color: theme.colorScheme.primary,
                      ),
                    ],
                  ),
                ),
                InkWell(
                  onTap: onOpenSettings,
                  borderRadius: BorderRadius.circular(8),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: theme.colorScheme.secondaryContainer,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.tune_rounded,
                          size: 13,
                          color: theme.colorScheme.onSecondaryContainer,
                        ),
                        const SizedBox(width: 4),
                        Text(
                          'إعدادات الأذان والإقامة',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: theme.colorScheme.onSecondaryContainer,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            for (var i = 0; i < FardPrayer.values.length; i++) ...[
              Builder(
                builder: (context) {
                  final p = FardPrayer.values[i];
                  final cfg = settings.configFor(p);
                  final t = schedule.timeFor(p);
                  final isNext = !nextInfo.isTomorrow && nextInfo.prayer == p;
                  final prayed = prayedSet.contains(
                    PrayedTrackerNotifier.keyFor(schedule.day, p),
                  );
                  return _PrayerRow(
                    name: p.titleAr,
                    timeFormatted: PrayerTimesService.formatClockTimeAr(t),
                    iqamaMinutes: cfg.iqamaOffsetMin,
                    iqamaEnabled: cfg.iqamaEnabled,
                    icon: prayerIcons[p] ?? Icons.mosque_rounded,
                    isNext: isNext,
                    prayed: prayed,
                    isDark: isDark,
                    onToggle: () => onTogglePrayed(p),
                  );
                },
              ),
              if (i < FardPrayer.values.length - 1) const SizedBox(height: 6),
            ],
          ],
        ),
      ),
    );
  }
}

class _PrayerRow extends StatelessWidget {
  const _PrayerRow({
    required this.name,
    required this.timeFormatted,
    required this.iqamaMinutes,
    required this.iqamaEnabled,
    required this.icon,
    required this.isNext,
    required this.prayed,
    required this.isDark,
    required this.onToggle,
  });

  final String name;
  final String timeFormatted;
  final int iqamaMinutes;
  final bool iqamaEnabled;
  final IconData icon;
  final bool isNext;
  final bool prayed;
  final bool isDark;
  final VoidCallback onToggle;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final highlightColor = isDark
        ? AppColors.emeraldMedium.withValues(alpha: 0.55)
        : AppColors.goldTint;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: isNext ? highlightColor : Colors.transparent,
        borderRadius: BorderRadius.circular(12),
        border: isNext
            ? Border.all(
                color: AppColors.goldPrimary.withValues(alpha: 0.8),
                width: 1.1,
              )
            : null,
      ),
      child: Row(
        children: [
          Icon(
            icon,
            size: 20,
            color: isNext
                ? (isDark ? AppColors.goldBright : AppColors.goldDark)
                : theme.colorScheme.primary,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  name,
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: isNext ? FontWeight.w800 : FontWeight.w700,
                  ),
                ),
                Text(
                  iqamaEnabled
                      ? '${AppStrings.iqamaPrefix} +$iqamaMinutes ${AppStrings.minutesShort}'
                      : 'الإقامة معطّلة',
                  style: TextStyle(
                    fontSize: 11.5,
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          Text(
            timeFormatted,
            style: const TextStyle(
              fontSize: 14.5,
              fontWeight: FontWeight.w700,
              fontFeatures: [FontFeature.tabularFigures()],
            ),
          ),
          const SizedBox(width: 10),
          InkWell(
            onTap: onToggle,
            borderRadius: BorderRadius.circular(20),
            child: Container(
              constraints: const BoxConstraints(minHeight: 36, minWidth: 68),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: prayed
                    ? AppColors.emeraldPrimary
                    : theme.colorScheme.surfaceContainerHighest,
                borderRadius: BorderRadius.circular(20),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    prayed ? Icons.check_circle_rounded : Icons.circle_outlined,
                    size: 15,
                    color: prayed
                        ? AppColors.goldBright
                        : theme.colorScheme.onSurfaceVariant,
                  ),
                  const SizedBox(width: 4),
                  Text(
                    AppStrings.prayedAction,
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                      color: prayed
                          ? Colors.white
                          : theme.colorScheme.onSurfaceVariant,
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

class _ContinueReadingCard extends StatelessWidget {
  const _ContinueReadingCard({
    required this.lastRead,
    required this.onOpenQuran,
  });

  final LastReadPosition lastRead;
  final VoidCallback onOpenQuran;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final suraLabel =
        lastRead.suraName.isNotEmpty ? 'سورة ${lastRead.suraName}' : 'القرآن الكريم';
    final subtitle =
        '$suraLabel · آية ${toArabicDigits(lastRead.aya)} · صفحة ${toArabicDigits(lastRead.page)}';
    return Card(
      child: InkWell(
        onTap: onOpenQuran,
        borderRadius: BorderRadius.circular(18),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            children: [
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  color: theme.colorScheme.primaryContainer,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Icon(
                  Icons.auto_stories_rounded,
                  color: theme.colorScheme.onPrimaryContainer,
                  size: 24,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      AppStrings.continueReadingTitle,
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      style: TextStyle(
                        fontSize: 13,
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              FilledButton.tonal(
                onPressed: onOpenQuran,
                child: const Text(AppStrings.continueReadingAction),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _LiveCountdownText extends ConsumerWidget {
  const _LiveCountdownText({required this.targetTime});

  final DateTime targetTime;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final now = ref.watch(liveClockProvider).value ?? DateTime.now();
    final remaining = targetTime.difference(now);
    final text = PrayerTimesService.formatCountdownLtr(
      remaining.isNegative ? Duration.zero : remaining,
    );
    return Text(
      text,
      textDirection: TextDirection.ltr,
      style: const TextStyle(
        color: AppColors.goldBright,
        fontSize: 25,
        fontWeight: FontWeight.w800,
        letterSpacing: 1.0,
        fontFeatures: [FontFeature.tabularFigures()],
      ),
    );
  }
}

class _QuickGrid extends StatelessWidget {
  const _QuickGrid({
    required this.onQuranTap,
    required this.onAzkarTap,
    required this.onQiblaTap,
    required this.onTasbeehTap,
    required this.onNamesTap,
    required this.onTrackerTap,
  });

  final VoidCallback onQuranTap;
  final VoidCallback onAzkarTap;
  final VoidCallback onQiblaTap;
  final VoidCallback onTasbeehTap;
  final VoidCallback onNamesTap;
  final VoidCallback onTrackerTap;

  @override
  Widget build(BuildContext context) {
    final items = [
      (AppStrings.featureMushaf, Icons.menu_book_rounded, onQuranTap),
      (AppStrings.tabAzkar, Icons.auto_awesome_rounded, onAzkarTap),
      (AppStrings.featureQibla, Icons.explore_rounded, onQiblaTap),
      (AppStrings.featureTasbeeh, Icons.touch_app_rounded, onTasbeehTap),
      (AppStrings.featureNames, Icons.star_outline_rounded, onNamesTap),
      (AppStrings.featureTracker, Icons.check_circle_outline_rounded, onTrackerTap),
    ];

    return GridView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      itemCount: items.length,
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 3,
        mainAxisSpacing: 10,
        crossAxisSpacing: 10,
        childAspectRatio: 1.08,
      ),
      itemBuilder: (context, index) {
        final (label, icon, onTap) = items[index];
        final theme = Theme.of(context);
        return Card(
          child: InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(18),
            child: Padding(
              padding: const EdgeInsets.all(10),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      color: theme.colorScheme.primaryContainer,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Icon(
                      icon,
                      size: 22,
                      color: theme.colorScheme.onPrimaryContainer,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}
