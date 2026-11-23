import 'package:flutter_test/flutter_test.dart';
import 'package:timezone/data/latest.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

import 'package:noor/features/prayer/alarm_scheduler.dart';
import 'package:noor/features/prayer/prayer_models.dart';
import 'package:noor/features/prayer/prayer_times_service.dart';

void main() {
  const service = PrayerTimesService();
  const scheduler = AlarmScheduler(prayerService: service);

  setUpAll(() {
    tzdata.initializeTimeZones();
  });

  group('PrayerTimesService accuracy & edge cases', () {
    test('Cairo Egyptian General Authority of Survey times on 2026-01-15', () {
      final cairoSettings = PrayerSettings.defaults(); // Cairo 30.0444, 31.2357
      final schedule = service.computeDay(
        DateTime(2026, 1, 15),
        cairoSettings,
        asLocal: false, // UTC instants
      );

      final cairoTz = tz.getLocation('Africa/Cairo');
      tz.TZDateTime toCairo(DateTime utc) => tz.TZDateTime.from(utc, cairoTz);

      final fajr = toCairo(schedule.timeFor(FardPrayer.fajr));
      final sunrise = toCairo(schedule.sunrise);
      final dhuhr = toCairo(schedule.timeFor(FardPrayer.dhuhr));
      final asr = toCairo(schedule.timeFor(FardPrayer.asr));
      final maghrib = toCairo(schedule.timeFor(FardPrayer.maghrib));
      final isha = toCairo(schedule.timeFor(FardPrayer.isha));

      // Strict chronological ordering
      expect(fajr.isBefore(sunrise), isTrue);
      expect(sunrise.isBefore(dhuhr), isTrue);
      expect(dhuhr.isBefore(asr), isTrue);
      expect(asr.isBefore(maghrib), isTrue);
      expect(maghrib.isBefore(isha), isTrue);

      // Published Cairo Jan 15 Egyptian-method benchmarks (±2 min tolerance):
      // Fajr ~05:20, Dhuhr ~12:04, Asr ~15:00, Maghrib ~17:17, Isha ~18:39 (UTC+2)
      expect(fajr.hour * 60 + fajr.minute, closeTo(5 * 60 + 20, 2));
      expect(dhuhr.hour * 60 + dhuhr.minute, closeTo(12 * 60 + 4, 2));
      expect(asr.hour * 60 + asr.minute, closeTo(15 * 60 + 0, 2));
      expect(maghrib.hour * 60 + maghrib.minute, closeTo(17 * 60 + 17, 2));
      expect(isha.hour * 60 + isha.minute, closeTo(18 * 60 + 39, 2));
    });

    test('Makkah Umm al-Qura times on 2026-03-15 (Isha = Maghrib + 90m)', () {
      final makkahSettings = PrayerSettings.defaults().copyWith(
        cityId: 'sa_makkah',
        cityName: 'مكة المكرمة',
        latitude: 21.4225,
        longitude: 39.8262,
        method: PrayerCalcMethod.ummAlQura,
      );
      final schedule = service.computeDay(
        DateTime(2026, 3, 15),
        makkahSettings,
        asLocal: false,
      );

      final maghrib = schedule.timeFor(FardPrayer.maghrib);
      final isha = schedule.timeFor(FardPrayer.isha);
      expect(isha.difference(maghrib).inMinutes, equals(90));
    });

    test('Africa/Cairo DST spring-forward and fall-back transitions stay smooth in UTC', () {
      final cairoTz = tz.getLocation('Africa/Cairo');
      final settings = PrayerSettings.defaults();

      // Spring-forward: Last Friday of April 2026 is April 24 (UTC+2 -> UTC+3)
      final beforeSpring = service.computeDay(
        DateTime(2026, 4, 23),
        settings,
        asLocal: false,
      );
      final afterSpring = service.computeDay(
        DateTime(2026, 4, 24),
        settings,
        asLocal: false,
      );

      final dhuhrBeforeUtc = beforeSpring.timeFor(FardPrayer.dhuhr);
      final dhuhrAfterUtc = afterSpring.timeFor(FardPrayer.dhuhr);
      // Astronomical UTC interval between consecutive days' Dhuhr is ~24h (±2 min)
      final utcDiffMin = dhuhrAfterUtc.difference(dhuhrBeforeUtc).inMinutes;
      expect(utcDiffMin, closeTo(24 * 60, 2));

      // Local Africa/Cairo clock jumps cleanly by +1 hour (UTC+2 -> UTC+3)
      final localBefore = tz.TZDateTime.from(dhuhrBeforeUtc, cairoTz);
      final localAfter = tz.TZDateTime.from(dhuhrAfterUtc, cairoTz);
      expect(localBefore.timeZoneOffset.inHours, equals(2));
      expect(localAfter.timeZoneOffset.inHours, equals(3));

      // Fall-back: Last Thursday of October 2026 is Oct 29 -> Oct 30 (UTC+3 -> UTC+2)
      final beforeFall = service.computeDay(
        DateTime(2026, 10, 29),
        settings,
        asLocal: false,
      );
      final afterFall = service.computeDay(
        DateTime(2026, 10, 30),
        settings,
        asLocal: false,
      );
      final fallUtcDiffMin = afterFall
          .timeFor(FardPrayer.dhuhr)
          .difference(beforeFall.timeFor(FardPrayer.dhuhr))
          .inMinutes;
      expect(fallUtcDiffMin, closeTo(24 * 60, 2));
    });

    test('High-latitude Oslo in June computes all 5 prayers without crashes', () {
      final osloSettings = PrayerSettings.defaults().copyWith(
        cityId: 'no_oslo',
        cityName: 'أوسلو',
        latitude: 59.9139,
        longitude: 10.7522,
        method: PrayerCalcMethod.muslimWorldLeague,
        highLatRule: HighLatRuleOption.seventhOfTheNight,
      );
      final schedule = service.computeDay(
        DateTime(2026, 6, 21),
        osloSettings,
        asLocal: false,
      );

      for (final p in FardPrayer.values) {
        expect(schedule.timeFor(p).millisecondsSinceEpoch, greaterThan(0));
      }
      expect(
        schedule.timeFor(FardPrayer.fajr).isBefore(schedule.timeFor(FardPrayer.dhuhr)),
        isTrue,
      );
      expect(
        schedule.timeFor(FardPrayer.dhuhr).isBefore(schedule.timeFor(FardPrayer.isha)),
        isTrue,
      );
    });

    test('Qibla direction matches Cairo (~136°) and London (~119°) within ±1°', () {
      final cairoQibla = service.qiblaBearing(30.0444, 31.2357);
      final londonQibla = service.qiblaBearing(51.5074, -0.1278);

      expect(cairoQibla, closeTo(136.0, 1.0));
      expect(londonQibla, closeTo(119.0, 1.0));
    });

    test('Hijri formatting applies manual offset days', () {
      final base = PrayerTimesService.formatHijriDate(
        DateTime(2026, 11, 20),
        offsetDays: 0,
      );
      final shifted = PrayerTimesService.formatHijriDate(
        DateTime(2026, 11, 20),
        offsetDays: 1,
      );
      expect(base, contains('هـ'));
      expect(shifted, isNot(equals(base)));
    });
  });

  group('AlarmScheduler 7-day schedule', () {
    test('generates 70 unique ordered future events (7 days × 5 adhan + 5 iqama)', () {
      final settings = PrayerSettings.defaults();
      final earlyMorning = DateTime(2026, 11, 20, 0, 5);
      final events = scheduler.buildSchedule(
        now: earlyMorning,
        settings: settings,
        days: 7,
      );

      expect(events.length, equals(70));

      // All strictly in the future, ordered chronologically, unique IDs
      final ids = <int>{};
      for (var i = 0; i < events.length; i++) {
        expect(events[i].time.isAfter(earlyMorning), isTrue);
        expect(ids.add(events[i].id), isTrue);
        if (i > 0) {
          expect(
            events[i].time.millisecondsSinceEpoch,
            greaterThanOrEqualTo(events[i - 1].time.millisecondsSinceEpoch),
          );
        }
      }

      // Verify Iqama = Adhan + configured offset for Fajr (+20 min) & Maghrib (+10 min)
      final firstFajrAdhan = events.firstWhere(
        (e) => e.prayer == FardPrayer.fajr && e.type == AlarmEventType.adhan,
      );
      final firstFajrIqama = events.firstWhere(
        (e) => e.prayer == FardPrayer.fajr && e.type == AlarmEventType.iqama,
      );
      expect(
        firstFajrIqama.time.difference(firstFajrAdhan.time).inMinutes,
        equals(20),
      );

      final firstMaghribAdhan = events.firstWhere(
        (e) => e.prayer == FardPrayer.maghrib && e.type == AlarmEventType.adhan,
      );
      final firstMaghribIqama = events.firstWhere(
        (e) => e.prayer == FardPrayer.maghrib && e.type == AlarmEventType.iqama,
      );
      expect(
        firstMaghribIqama.time.difference(firstMaghribAdhan.time).inMinutes,
        equals(10),
      );
    });

    test('excludes disabled prayers and includes enabled pre-adhan alerts', () {
      var settings = PrayerSettings.defaults();
      // Disable Fajr Adhan & Iqama completely
      settings = settings.updatePrayer(
        FardPrayer.fajr,
        (c) => c.copyWith(adhanEnabled: false, iqamaEnabled: false),
      );
      // Enable Pre-Adhan (10 min before) for Maghrib
      settings = settings.updatePrayer(
        FardPrayer.maghrib,
        (c) => c.copyWith(preAdhanEnabled: true, preAdhanOffsetMin: 10),
      );

      final events = scheduler.buildSchedule(
        now: DateTime(2026, 11, 20, 0, 5),
        settings: settings,
        days: 7,
      );

      // 70 - 14 (disabled Fajr adhan+iqama) + 7 (Maghrib pre-adhan) = 63
      expect(events.length, equals(63));
      expect(events.where((e) => e.prayer == FardPrayer.fajr), isEmpty);
      expect(
        events.where((e) => e.type == AlarmEventType.preAdhan).length,
        equals(7),
      );
    });
  });
}
