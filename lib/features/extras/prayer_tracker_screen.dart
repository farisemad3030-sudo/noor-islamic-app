import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_colors.dart';
import '../prayer/prayer_models.dart';
import '../prayer/prayer_providers.dart';
import 'extras_models.dart';

class PrayerTrackerScreen extends ConsumerWidget {
  const PrayerTrackerScreen({super.key});

  static const _arabicWeekdaysShort = <int, String>{
    DateTime.monday: 'الإثنين',
    DateTime.tuesday: 'الثلاثاء',
    DateTime.wednesday: 'الأربعاء',
    DateTime.thursday: 'الخميس',
    DateTime.friday: 'الجمعة',
    DateTime.saturday: 'السبت',
    DateTime.sunday: 'الأحد',
  };

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final prayedLog = ref.watch(prayedTrackerProvider);
    final prayerSettings = ref.watch(prayerSettingsProvider);
    final prayerService = ref.watch(prayerTimesServiceProvider);

    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final todaySchedule = prayerService.computeDay(today, prayerSettings);

    final todayCount = PrayerTrackerStats.dayCount(today, prayedLog);
    final streak = PrayerTrackerStats.currentFullDayStreak(today, prayedLog);
    final weekRate = PrayerTrackerStats.completionRate(today, 7, prayedLog);
    final monthRate = PrayerTrackerStats.completionRate(today, 30, prayedLog);
    final monthFullDays = PrayerTrackerStats.fullDaysInLast(today, 30, prayedLog);

    final last7Days = List.generate(7, (i) => today.subtract(Duration(days: i)));
    final last30Days =
        List.generate(30, (i) => today.subtract(Duration(days: 29 - i)));

    return Scaffold(
      appBar: AppBar(
        title: const Text('متابعة الصلوات'),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 10, 16, 28),
        children: [
          // Hero summary card
          Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                begin: Alignment.topRight,
                end: Alignment.bottomLeft,
                colors: [AppColors.emeraldPrimary, AppColors.emeraldDeep],
              ),
              borderRadius: BorderRadius.circular(20),
              border: Border.all(
                color: AppColors.goldPrimary.withValues(alpha: 0.5),
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.goldPrimary.withValues(alpha: 0.2),
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(
                            Icons.local_fire_department_rounded,
                            size: 16,
                            color: AppColors.goldBright,
                          ),
                          const SizedBox(width: 4),
                          Text(
                            'سلسلة الالتزام: ${toArabicDigitsExtras(streak)} يوم',
                            style: const TextStyle(
                              color: AppColors.goldBright,
                              fontWeight: FontWeight.w800,
                              fontSize: 12.5,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const Spacer(),
                    Text(
                      'اليوم: ${toArabicDigitsExtras(todayCount)} / ٥',
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w800,
                        fontSize: 14,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    Expanded(
                      child: _HeroMetric(
                        label: 'التزام الأسبوع',
                        value: '${toArabicDigitsExtras((weekRate * 100).round())}٪',
                      ),
                    ),
                    Expanded(
                      child: _HeroMetric(
                        label: 'التزام ٣٠ يوماً',
                        value:
                            '${toArabicDigitsExtras((monthRate * 100).round())}٪',
                      ),
                    ),
                    Expanded(
                      child: _HeroMetric(
                        label: 'أيام كاملة (٣٠ ي)',
                        value: toArabicDigitsExtras(monthFullDays),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),

          const SizedBox(height: 16),

          // Today's 5 prayers interactive check-in
          Text(
            'صلوات اليوم',
            style: theme.textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w800,
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 8),
          Card(
            child: Column(
              children: [
                for (var i = 0; i < FardPrayer.values.length; i++) ...[
                  if (i > 0) const Divider(height: 1),
                  Builder(
                    builder: (context) {
                      final prayer = FardPrayer.values[i];
                      final key = PrayerTrackerStats.entryKey(today, prayer);
                      final done = prayedLog.contains(key);
                      final t = todaySchedule.timeFor(prayer);
                      return ListTile(
                        minTileHeight: 58,
                        leading: Container(
                          width: 38,
                          height: 38,
                          decoration: BoxDecoration(
                            color: done
                                ? AppColors.success.withValues(alpha: 0.16)
                                : theme.colorScheme.surfaceContainerHighest,
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Icon(
                            done
                                ? Icons.check_circle_rounded
                                : Icons.radio_button_unchecked_rounded,
                            color: done
                                ? AppColors.success
                                : theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                        title: Text(
                          prayer.titleAr,
                          style: const TextStyle(
                            fontWeight: FontWeight.w800,
                            fontSize: 15,
                          ),
                        ),
                        subtitle: Text(
                          _formatClockAr(t),
                          style: TextStyle(
                            fontSize: 12.5,
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                        trailing: FilledButton.tonal(
                          onPressed: () {
                            HapticFeedback.selectionClick();
                            ref
                                .read(prayedTrackerProvider.notifier)
                                .toggle(today, prayer);
                          },
                          style: FilledButton.styleFrom(
                            backgroundColor: done
                                ? AppColors.success.withValues(alpha: 0.18)
                                : null,
                            foregroundColor: done ? AppColors.success : null,
                          ),
                          child: Text(done ? 'تمّت ✓' : 'صلّيت'),
                        ),
                        onTap: () {
                          HapticFeedback.selectionClick();
                          ref
                              .read(prayedTrackerProvider.notifier)
                              .toggle(today, prayer);
                        },
                      );
                    },
                  ),
                ],
              ],
            ),
          ),

          const SizedBox(height: 18),

          // 7-Day Interactive Matrix
          Text(
            'جدول آخر ٧ أيام (اضغط للتعديل)',
            style: theme.textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w800,
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 8),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                children: [
                  Row(
                    children: [
                      const SizedBox(width: 72),
                      for (final p in FardPrayer.values)
                        Expanded(
                          child: Text(
                            p.titleAr,
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w800,
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  for (final day in last7Days)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      child: Row(
                        children: [
                          SizedBox(
                            width: 72,
                            child: Text(
                              _dayLabel(day, today),
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: day == today
                                    ? FontWeight.w800
                                    : FontWeight.w600,
                                color: day == today
                                    ? theme.colorScheme.primary
                                    : theme.colorScheme.onSurface,
                              ),
                            ),
                          ),
                          for (final p in FardPrayer.values)
                            Expanded(
                              child: Center(
                                child: InkWell(
                                  borderRadius: BorderRadius.circular(10),
                                  onTap: () {
                                    HapticFeedback.selectionClick();
                                    ref
                                        .read(prayedTrackerProvider.notifier)
                                        .toggle(day, p);
                                  },
                                  child: Builder(
                                    builder: (context) {
                                      final checked = prayedLog.contains(
                                        PrayerTrackerStats.entryKey(day, p),
                                      );
                                      final reduced =
                                          MediaQuery.disableAnimationsOf(context);
                                      return AnimatedContainer(
                                        duration: reduced
                                            ? Duration.zero
                                            : const Duration(milliseconds: 180),
                                        curve: Curves.easeOutCubic,
                                        width: 34,
                                        height: 34,
                                        decoration: BoxDecoration(
                                          color: checked
                                              ? AppColors.success
                                              : theme.colorScheme
                                                  .surfaceContainerHighest,
                                          borderRadius:
                                              BorderRadius.circular(9),
                                        ),
                                        child: Icon(
                                          checked
                                              ? Icons.check_rounded
                                              : Icons.remove_rounded,
                                          size: 18,
                                          color: checked
                                              ? Colors.white
                                              : theme.colorScheme
                                                  .onSurfaceVariant
                                                  .withValues(alpha: 0.45),
                                        ),
                                      );
                                    },
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
          ),

          const SizedBox(height: 18),

          // 30-Day Activity Overview
          Text(
            'نظرة على آخر ٣٠ يوماً',
            style: theme.textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w800,
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 8),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      for (final day in last30Days)
                        Builder(
                          builder: (context) {
                            final cnt =
                                PrayerTrackerStats.dayCount(day, prayedLog);
                            Color cellColor;
                            if (cnt == 5) {
                              cellColor = AppColors.success;
                            } else if (cnt >= 3) {
                              cellColor = AppColors.goldPrimary;
                            } else if (cnt >= 1) {
                              cellColor =
                                  AppColors.goldPrimary.withValues(alpha: 0.42);
                            } else {
                              cellColor =
                                  theme.colorScheme.surfaceContainerHighest;
                            }
                            return Tooltip(
                              message:
                                  '${day.day}/${day.month}: ${toArabicDigitsExtras(cnt)} من ٥',
                              child: Container(
                                width: 28,
                                height: 28,
                                alignment: Alignment.center,
                                decoration: BoxDecoration(
                                  color: cellColor,
                                  borderRadius: BorderRadius.circular(7),
                                  border: day == today
                                      ? Border.all(
                                          color: theme.colorScheme.primary,
                                          width: 1.8,
                                        )
                                      : null,
                                ),
                                child: Text(
                                  toArabicDigitsExtras(cnt),
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w800,
                                    color: cnt >= 3
                                        ? Colors.white
                                        : theme.colorScheme.onSurfaceVariant,
                                  ),
                                ),
                              ),
                            );
                          },
                        ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const _LegendDot(color: AppColors.success, label: '٥/٥ كاملة'),
                      const SizedBox(width: 14),
                      const _LegendDot(
                        color: AppColors.goldPrimary,
                        label: 'جزئية',
                      ),
                      const SizedBox(width: 14),
                      _LegendDot(
                        color: theme.colorScheme.surfaceContainerHighest,
                        label: 'غير مسجلة',
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  String _dayLabel(DateTime day, DateTime today) {
    if (day == today) return 'اليوم';
    if (day == today.subtract(const Duration(days: 1))) return 'أمس';
    return _arabicWeekdaysShort[day.weekday] ?? '';
  }

  String _formatClockAr(DateTime dt) {
    final h12 = dt.hour % 12 == 0 ? 12 : dt.hour % 12;
    final period = dt.hour < 12 ? 'ص' : 'م';
    final min = dt.minute.toString().padLeft(2, '0');
    return '${toArabicDigitsExtras(h12)}:${toArabicDigitsExtras(min)} $period';
  }
}

class _HeroMetric extends StatelessWidget {
  const _HeroMetric({
    required this.label,
    required this.value,
  });

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Text(
          value,
          style: const TextStyle(
            fontSize: 22,
            fontWeight: FontWeight.w800,
            color: Colors.white,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          label,
          textAlign: TextAlign.center,
          style: const TextStyle(
            fontSize: 11.5,
            color: Colors.white70,
          ),
        ),
      ],
    );
  }
}

class _LegendDot extends StatelessWidget {
  const _LegendDot({
    required this.color,
    required this.label,
  });

  final Color color;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 12,
          height: 12,
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(3),
          ),
        ),
        const SizedBox(width: 5),
        Text(label, style: const TextStyle(fontSize: 11.5)),
      ],
    );
  }
}
