import 'prayer_models.dart';
import 'prayer_times_service.dart';

/// Builds the rolling 7-day alarm schedule (ADHAN, IQAMA, PRE_ADHAN) in UTC epoch order.
class AlarmScheduler {
  const AlarmScheduler({this.prayerService = const PrayerTimesService()});

  final PrayerTimesService prayerService;

  /// Generates all future events for the next [days] days (default 7) relative to [now].
  List<ScheduledAlarmItem> buildSchedule({
    required DateTime now,
    required PrayerSettings settings,
    int days = 7,
  }) {
    final items = <ScheduledAlarmItem>[];
    final startDay = DateTime(now.year, now.month, now.day);

    for (var d = 0; d < days; d++) {
      final currentDay = startDay.add(Duration(days: d));
      final schedule = prayerService.computeDay(currentDay, settings);
      final daySeed =
          (currentDay.year % 100) * 10000 + currentDay.month * 100 + currentDay.day;

      for (final prayer in FardPrayer.values) {
        final cfg = settings.configFor(prayer);
        final adhanTime = schedule.timeFor(prayer);

        // 1. Optional Pre-Adhan alert
        if (cfg.preAdhanEnabled && cfg.preAdhanOffsetMin > 0) {
          final preTime =
              adhanTime.subtract(Duration(minutes: cfg.preAdhanOffsetMin));
          if (preTime.isAfter(now)) {
            items.add(
              ScheduledAlarmItem(
                id: daySeed * 100 + prayer.index1 * 10 + 1,
                type: AlarmEventType.preAdhan,
                prayer: prayer,
                time: preTime,
                soundId: 'iqama_chime',
              ),
            );
          }
        }

        // 2. Full Adhan alarm
        if (cfg.adhanEnabled && adhanTime.isAfter(now)) {
          items.add(
            ScheduledAlarmItem(
              id: daySeed * 100 + prayer.index1 * 10 + 2,
              type: AlarmEventType.adhan,
              prayer: prayer,
              time: adhanTime,
              soundId: cfg.adhanSound,
            ),
          );
        }

        // 3. Iqama alarm (derived from Adhan time + offset)
        if (cfg.iqamaEnabled && cfg.iqamaOffsetMin > 0) {
          final iqamaTime =
              adhanTime.add(Duration(minutes: cfg.iqamaOffsetMin));
          if (iqamaTime.isAfter(now)) {
            items.add(
              ScheduledAlarmItem(
                id: daySeed * 100 + prayer.index1 * 10 + 3,
                type: AlarmEventType.iqama,
                prayer: prayer,
                time: iqamaTime,
                soundId: cfg.iqamaSound,
              ),
            );
          }
        }
      }
    }

    items.sort((a, b) => a.time.compareTo(b.time));
    return items;
  }
}
