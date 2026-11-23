import 'package:adhan_dart/adhan_dart.dart';
import 'package:hijri/hijri_calendar.dart';

import 'prayer_models.dart';

/// Pure, 100% offline prayer times, Qibla bearing, and Hijri calendar service.
class PrayerTimesService {
  const PrayerTimesService();

  static const _arabicWeekdays = <int, String>{
    DateTime.monday: 'الإثنين',
    DateTime.tuesday: 'الثلاثاء',
    DateTime.wednesday: 'الأربعاء',
    DateTime.thursday: 'الخميس',
    DateTime.friday: 'الجمعة',
    DateTime.saturday: 'السبت',
    DateTime.sunday: 'الأحد',
  };

  static const _arabicGregorianMonths = <int, String>{
    1: 'يناير',
    2: 'فبراير',
    3: 'مارس',
    4: 'أبريل',
    5: 'مايو',
    6: 'يونيو',
    7: 'يوليو',
    8: 'أغسطس',
    9: 'سبتمبر',
    10: 'أكتوبر',
    11: 'نوفمبر',
    12: 'ديسمبر',
  };

  /// Computes UTC prayer instants for [day] (using year/month/day) and converts
  /// them to local [DateTime]s (or keeps UTC instants when [asLocal] is false).
  DailyPrayerSchedule computeDay(
    DateTime day,
    PrayerSettings settings, {
    bool asLocal = true,
  }) {
    final utcDate = DateTime.utc(day.year, day.month, day.day);
    final coordinates = Coordinates(settings.latitude, settings.longitude);
    final params = _buildCalculationParameters(settings);

    final raw = PrayerTimes(
      date: utcDate,
      coordinates: coordinates,
      calculationParameters: params,
      precision: true,
    );

    final dstDuration = Duration(hours: settings.dstOffsetHours);

    DateTime wrap(DateTime utcInstant, {int extraMinutes = 0}) {
      final adjustedUtc = utcInstant
          .add(dstDuration)
          .add(Duration(minutes: extraMinutes));
      return asLocal ? adjustedUtc.toLocal() : adjustedUtc;
    }

    final times = <FardPrayer, DateTime>{
      FardPrayer.fajr: wrap(
        raw.fajr,
        extraMinutes: settings.configFor(FardPrayer.fajr).minuteAdjustment,
      ),
      FardPrayer.dhuhr: wrap(
        raw.dhuhr,
        extraMinutes: settings.configFor(FardPrayer.dhuhr).minuteAdjustment,
      ),
      FardPrayer.asr: wrap(
        raw.asr,
        extraMinutes: settings.configFor(FardPrayer.asr).minuteAdjustment,
      ),
      FardPrayer.maghrib: wrap(
        raw.maghrib,
        extraMinutes: settings.configFor(FardPrayer.maghrib).minuteAdjustment,
      ),
      FardPrayer.isha: wrap(
        raw.isha,
        extraMinutes: settings.configFor(FardPrayer.isha).minuteAdjustment,
      ),
    };

    return DailyPrayerSchedule(
      day: DateTime(day.year, day.month, day.day),
      sunrise: wrap(raw.sunrise),
      times: times,
      hijriDateAr: formatHijriDate(day, offsetDays: settings.hijriOffsetDays),
      gregorianDateAr: formatGregorianDate(day),
    );
  }

  /// Determines the upcoming prayer relative to [now] across today and tomorrow.
  NextPrayerInfo resolveNextPrayer(DateTime now, PrayerSettings settings) {
    final todaySchedule = computeDay(now, settings);
    for (final prayer in FardPrayer.values) {
      final t = todaySchedule.timeFor(prayer);
      if (t.isAfter(now)) {
        return NextPrayerInfo(
          prayer: prayer,
          time: t,
          remaining: t.difference(now),
          isTomorrow: false,
        );
      }
    }

    final tomorrow = now.add(const Duration(days: 1));
    final tomorrowSchedule = computeDay(tomorrow, settings);
    final fajrTomorrow = tomorrowSchedule.timeFor(FardPrayer.fajr);
    return NextPrayerInfo(
      prayer: FardPrayer.fajr,
      time: fajrTomorrow,
      remaining: fajrTomorrow.difference(now),
      isTomorrow: true,
    );
  }

  /// Computes great-circle Qibla bearing in degrees from North [0..360).
  double qiblaBearing(double latitude, double longitude) {
    return Qibla.qibla(Coordinates(latitude, longitude));
  }

  CalculationParameters _buildCalculationParameters(PrayerSettings s) {
    final base = switch (s.method) {
      PrayerCalcMethod.egyptian => CalculationMethodParameters.egyptian(),
      PrayerCalcMethod.ummAlQura => CalculationMethodParameters.ummAlQura(),
      PrayerCalcMethod.muslimWorldLeague =>
        CalculationMethodParameters.muslimWorldLeague(),
      PrayerCalcMethod.karachi => CalculationMethodParameters.karachi(),
      PrayerCalcMethod.dubai => CalculationMethodParameters.dubai(),
      PrayerCalcMethod.qatar => CalculationMethodParameters.qatar(),
      PrayerCalcMethod.kuwait => CalculationMethodParameters.kuwait(),
      PrayerCalcMethod.northAmerica =>
        CalculationMethodParameters.northAmerica(),
      PrayerCalcMethod.moonsightingCommittee =>
        CalculationMethodParameters.moonsightingCommittee(),
    };

    base.madhab =
        s.madhab == AsrMadhab.hanafi ? Madhab.hanafi : Madhab.shafi;
    base.highLatitudeRule = switch (s.highLatRule) {
      HighLatRuleOption.middleOfTheNight => HighLatitudeRule.middleOfTheNight,
      HighLatRuleOption.seventhOfTheNight => HighLatitudeRule.seventhOfTheNight,
      HighLatRuleOption.twilightAngle => HighLatitudeRule.twilightAngle,
    };
    return base;
  }

  static String formatHijriDate(DateTime date, {int offsetDays = 0}) {
    HijriCalendar.setLocal('ar');
    final adjusted = DateTime(date.year, date.month, date.day)
        .add(Duration(days: offsetDays));
    final h = HijriCalendar.fromDate(adjusted);
    final dayStr = toEasternArabicDigits(h.hDay.toString());
    final yearStr = toEasternArabicDigits(h.hYear.toString());
    return '$dayStr ${h.longMonthName} $yearStr هـ';
  }

  static String formatGregorianDate(DateTime date) {
    final weekday = _arabicWeekdays[date.weekday] ?? '';
    final dayStr = toEasternArabicDigits(date.day.toString());
    final monthName = _arabicGregorianMonths[date.month] ?? '';
    final yearStr = toEasternArabicDigits(date.year.toString());
    return '$weekday، $dayStr $monthName $yearStr م';
  }

  static String formatClockTimeAr(DateTime localTime) {
    final hour24 = localTime.hour;
    final minute = localTime.minute;
    final isPm = hour24 >= 12;
    final hour12 = hour24 % 12 == 0 ? 12 : hour24 % 12;
    final hStr = toEasternArabicDigits(hour12.toString().padLeft(2, '0'));
    final mStr = toEasternArabicDigits(minute.toString().padLeft(2, '0'));
    final suffix = isPm ? 'م' : 'ص';
    return '$hStr:$mStr $suffix';
  }

  static String formatCountdownLtr(Duration duration) {
    final totalSeconds = duration.inSeconds.clamp(0, 359999);
    final hours = (totalSeconds ~/ 3600).toString().padLeft(2, '0');
    final minutes = ((totalSeconds % 3600) ~/ 60).toString().padLeft(2, '0');
    final seconds = (totalSeconds % 60).toString().padLeft(2, '0');
    return '$hours:$minutes:$seconds';
  }

  static String toEasternArabicDigits(String input) {
    const western = ['0', '1', '2', '3', '4', '5', '6', '7', '8', '9'];
    const eastern = ['٠', '١', '٢', '٣', '٤', '٥', '٦', '٧', '٨', '٩'];
    var out = input;
    for (var i = 0; i < 10; i++) {
      out = out.replaceAll(western[i], eastern[i]);
    }
    return out;
  }
}
