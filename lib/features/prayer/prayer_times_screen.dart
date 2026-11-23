import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/router.dart';
import '../../core/theme/app_colors.dart';
import 'prayer_models.dart';
import 'prayer_providers.dart';
import 'prayer_times_service.dart';

class PrayerTimesScreen extends ConsumerStatefulWidget {
  const PrayerTimesScreen({super.key});

  @override
  ConsumerState<PrayerTimesScreen> createState() => _PrayerTimesScreenState();
}

class _PrayerTimesScreenState extends ConsumerState<PrayerTimesScreen> {
  int _dayOffset = 0;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final settings = ref.watch(prayerSettingsProvider);
    final service = ref.watch(prayerTimesServiceProvider);
    final prayedSet = ref.watch(prayedTrackerProvider);
    final now = ref.watch(minuteClockProvider);

    final targetDay = DateTime(now.year, now.month, now.day)
        .add(Duration(days: _dayOffset));
    final schedule = service.computeDay(targetDay, settings);
    final nextInfo = service.resolveNextPrayer(now, settings);

    return Scaffold(
      appBar: AppBar(
        title: const Text('مواقيت الصلاة والتقويم'),
        actions: [
          IconButton(
            tooltip: 'فحص التنبيهات',
            onPressed: () => context.push(AppRoutes.reminderCheck),
            icon: const Icon(Icons.fact_check_outlined),
          ),
          IconButton(
            tooltip: 'إعدادات المواقيت والأذان',
            onPressed: () => context.push(AppRoutes.prayerSettings),
            icon: const Icon(Icons.tune_rounded),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
        children: [
          // Day Navigator Card
          Card(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
              child: Row(
                children: [
                  IconButton(
                    tooltip: 'اليوم السابق',
                    onPressed: () => setState(() => _dayOffset--),
                    icon: const Icon(Icons.chevron_left_rounded),
                  ),
                  Expanded(
                    child: Column(
                      children: [
                        Text(
                          schedule.hijriDateAr,
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          schedule.gregorianDateAr,
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 12.5,
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                        if (_dayOffset != 0) ...[
                          const SizedBox(height: 6),
                          InkWell(
                            onTap: () => setState(() => _dayOffset = 0),
                            borderRadius: BorderRadius.circular(12),
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 3,
                              ),
                              decoration: BoxDecoration(
                                color: theme.colorScheme.primaryContainer,
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: Text(
                                'العودة إلى اليوم',
                                style: TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w700,
                                  color: theme.colorScheme.onPrimaryContainer,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: 'اليوم التالي',
                    onPressed: () => setState(() => _dayOffset++),
                    icon: const Icon(Icons.chevron_right_rounded),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          // Sunrise & Location Info Strip
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Row(
                    children: [
                      Icon(
                        Icons.location_on_rounded,
                        size: 18,
                        color: theme.colorScheme.primary,
                      ),
                      const SizedBox(width: 6),
                      Text(
                        '${settings.cityName}، ${settings.countryName}',
                        style: const TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                  Row(
                    children: [
                      const Icon(
                        Icons.wb_twilight_rounded,
                        size: 18,
                        color: AppColors.goldPrimary,
                      ),
                      const SizedBox(width: 6),
                      Text(
                        'الشروق: ${PrayerTimesService.formatClockTimeAr(schedule.sunrise)}',
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          // 5 Prayers Detailed List
          for (final prayer in FardPrayer.values) ...[
            _DetailedPrayerCard(
              prayer: prayer,
              adhanTime: schedule.timeFor(prayer),
              config: settings.configFor(prayer),
              isNext: _dayOffset == 0 &&
                  !nextInfo.isTomorrow &&
                  nextInfo.prayer == prayer,
              isDark: isDark,
              prayed: prayedSet.contains(
                PrayedTrackerNotifier.keyFor(targetDay, prayer),
              ),
              onTogglePrayed: () {
                ref
                    .read(prayedTrackerProvider.notifier)
                    .toggle(targetDay, prayer);
              },
            ),
            const SizedBox(height: 10),
          ],
          const SizedBox(height: 8),
          FilledButton.tonalIcon(
            onPressed: () => context.push(AppRoutes.prayerSettings),
            icon: const Icon(Icons.settings_rounded),
            label: const Text('تخصيص الأذان والإقامة وطريقة الحساب'),
          ),
        ],
      ),
    );
  }
}

class _DetailedPrayerCard extends StatelessWidget {
  const _DetailedPrayerCard({
    required this.prayer,
    required this.adhanTime,
    required this.config,
    required this.isNext,
    required this.isDark,
    required this.prayed,
    required this.onTogglePrayed,
  });

  final FardPrayer prayer;
  final DateTime adhanTime;
  final PerPrayerConfig config;
  final bool isNext;
  final bool isDark;
  final bool prayed;
  final VoidCallback onTogglePrayed;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final iqamaTime = adhanTime.add(Duration(minutes: config.iqamaOffsetMin));

    return Card(
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: BorderSide(
          color: isNext ? AppColors.goldPrimary : theme.colorScheme.outline,
          width: isNext ? 1.6 : 1.0,
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Row(
          children: [
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: isNext
                    ? AppColors.emeraldPrimary
                    : theme.colorScheme.primaryContainer,
                borderRadius: BorderRadius.circular(12),
              ),
              alignment: Alignment.center,
              child: Icon(
                config.adhanEnabled
                    ? Icons.notifications_active_rounded
                    : Icons.notifications_off_outlined,
                color: isNext
                    ? AppColors.goldBright
                    : theme.colorScheme.onPrimaryContainer,
                size: 21,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Text(
                        prayer.titleAr,
                        style: const TextStyle(
                          fontSize: 16.5,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      if (isNext) ...[
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: AppColors.goldPrimary.withValues(alpha: 0.2),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Text(
                            'القادمة',
                            style: TextStyle(
                              fontSize: 10.5,
                              fontWeight: FontWeight.w800,
                              color: isDark
                                  ? AppColors.goldBright
                                  : AppColors.goldDark,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 3),
                  Text(
                    config.iqamaEnabled
                        ? 'الإقامة: ${PrayerTimesService.formatClockTimeAr(iqamaTime)} (+${config.iqamaOffsetMin} د)'
                        : 'تنبيه الإقامة معطّل',
                    style: TextStyle(
                      fontSize: 12,
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  PrayerTimesService.formatClockTimeAr(adhanTime),
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 6),
                InkWell(
                  onTap: onTogglePrayed,
                  borderRadius: BorderRadius.circular(16),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: prayed
                          ? AppColors.emeraldPrimary
                          : theme.colorScheme.surfaceContainerHighest,
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: Text(
                      prayed ? 'صلّيت ✓' : 'صلّيت',
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                        color: prayed
                            ? Colors.white
                            : theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
