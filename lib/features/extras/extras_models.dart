import 'dart:convert';
import 'dart:math' as math;

import '../../core/utils/arabic_utils.dart';
import '../prayer/prayer_models.dart';
import '../prayer/prayer_times_service.dart';

/// Strip Arabic diacritics & normalize alef/ya/ta marbuta for search.
String normalizeExtrasArabic(String input) =>
    ArabicUtils.normalizeForSearch(input);

/// Convert Western digits to Eastern Arabic-Indic digits for UI polish.
String toArabicDigitsExtras(Object value) => ArabicUtils.toArabicDigits(value);

// ============================================================================
// 1. 99 Names of Allah (أسماء الله الحسنى)
// ============================================================================

class NameEvidence {
  const NameEvidence({
    required this.text,
    required this.source,
  });

  final String text;
  final String source;

  factory NameEvidence.fromJson(Map<String, dynamic> json) {
    return NameEvidence(
      text: (json['text'] as String? ?? '').trim(),
      source: (json['source'] as String? ?? '').trim(),
    );
  }
}

class NameOfAllah {
  const NameOfAllah({
    required this.id,
    required this.name,
    required this.nameArabic,
    required this.meaning,
    required this.explanation,
    required this.searchText,
    required this.quranEvidence,
    required this.hadithEvidence,
    this.bookChapter,
    this.bookPage,
  });

  final int id;
  final String name;
  final String nameArabic;
  final String meaning;
  final String explanation;
  final String searchText;
  final List<NameEvidence> quranEvidence;
  final List<NameEvidence> hadithEvidence;
  final String? bookChapter;
  final int? bookPage;

  factory NameOfAllah.fromJson(Map<String, dynamic> json) {
    final qEv = (json['quranEvidence'] as List<dynamic>? ?? const [])
        .whereType<Map<String, dynamic>>()
        .map(NameEvidence.fromJson)
        .toList(growable: false);
    final hEv = (json['hadithEvidence'] as List<dynamic>? ?? const [])
        .whereType<Map<String, dynamic>>()
        .map(NameEvidence.fromJson)
        .toList(growable: false);
    final nameAr = (json['nameArabic'] as String? ?? '').trim();
    final plain = (json['name'] as String? ?? nameAr).trim();
    final meaning = (json['meaning'] as String? ?? '').trim();
    return NameOfAllah(
      id: (json['id'] as num?)?.toInt() ?? 0,
      name: plain,
      nameArabic: nameAr,
      meaning: meaning,
      explanation: (json['explanation'] as String? ?? '').trim(),
      searchText: (json['searchText'] as String? ??
              normalizeExtrasArabic('$nameAr $plain $meaning'))
          .trim(),
      quranEvidence: qEv,
      hadithEvidence: hEv,
      bookChapter: json['bookChapter'] as String?,
      bookPage: (json['bookPage'] as num?)?.toInt(),
    );
  }
}

class NamesOfAllahDataset {
  const NamesOfAllahDataset({
    required this.source,
    required this.license,
    required this.names,
  });

  final String source;
  final String license;
  final List<NameOfAllah> names;

  factory NamesOfAllahDataset.fromJsonString(String raw) {
    final map = jsonDecode(raw) as Map<String, dynamic>;
    final list = (map['names'] as List<dynamic>? ?? const [])
        .whereType<Map<String, dynamic>>()
        .map(NameOfAllah.fromJson)
        .toList(growable: false);
    return NamesOfAllahDataset(
      source: map['source'] as String? ?? '',
      license: map['license'] as String? ?? '',
      names: list,
    );
  }
}

// ============================================================================
// 2. Qibla & Sensor Math
// ============================================================================

enum QiblaAccuracyLevel {
  high,
  medium,
  low,
}

abstract final class QiblaMath {
  static const double kaabaLat = 21.422487;
  static const double kaabaLng = 39.826206;
  static const double _earthRadiusKm = 6371.0088;

  /// Classifies `flutter_compass` error-degree accuracy (`<= 0` unknown,
  /// Android: `15` high / `30` medium / `45` low; iOS: degrees error where smaller is better).
  static QiblaAccuracyLevel classifyAccuracy(double? accuracy) {
    if (accuracy == null || accuracy <= 0) return QiblaAccuracyLevel.low;
    if (accuracy <= 15.0) return QiblaAccuracyLevel.high;
    if (accuracy <= 30.0) return QiblaAccuracyLevel.medium;
    return QiblaAccuracyLevel.low;
  }

  /// Converts a Magnetic North heading in degrees into a normalized True North
  /// heading `[0, 360)` by adding geomagnetic declination (East positive).
  static double magneticToTrueHeading(
    double magneticHeading,
    double declinationDegrees,
  ) {
    return ((magneticHeading + declinationDegrees) % 360.0 + 360.0) % 360.0;
  }

  /// Great-circle Haversine distance in kilometers to the Kaaba in Makkah.
  static double distanceToMakkahKm(double lat, double lng) {
    final dLat = _degToRad(kaabaLat - lat);
    final dLng = _degToRad(kaabaLng - lng);
    final lat1 = _degToRad(lat);
    final lat2 = _degToRad(kaabaLat);

    final a = math.pow(math.sin(dLat / 2), 2) +
        math.cos(lat1) * math.cos(lat2) * math.pow(math.sin(dLng / 2), 2);
    final c = 2 * math.atan2(math.sqrt(a), math.sqrt(1 - a));
    return _earthRadiusKm * c;
  }

  /// Signed shortest angular difference in degrees in `[-180, 180]`.
  /// Positive means rotate clockwise (right); negative means counter-clockwise (left).
  static double relativeQiblaAngle({
    required double qiblaBearing,
    required double heading,
  }) {
    var diff = (qiblaBearing - heading) % 360.0;
    if (diff > 180.0) diff -= 360.0;
    if (diff < -180.0) diff += 360.0;
    return diff;
  }

  /// True when the phone points within [toleranceDegrees] of the Qibla.
  static bool isAligned({
    required double qiblaBearing,
    required double heading,
    double toleranceDegrees = 5.0,
  }) {
    return relativeQiblaAngle(qiblaBearing: qiblaBearing, heading: heading)
            .abs() <=
        toleranceDegrees;
  }

  /// Computes tilt angle in degrees away from flat horizontal using accelerometer vector.
  static double tiltDegreesFromAccelerometer(double x, double y, double z) {
    final norm = math.sqrt(x * x + y * y + z * z);
    if (norm < 0.001) return 0.0;
    final cosAngle = (z.abs() / norm).clamp(0.0, 1.0);
    return math.acos(cosAngle) * 180.0 / math.pi;
  }

  static bool isPhoneFlat(
    double x,
    double y,
    double z, {
    double maxTiltDegrees = 22.0,
  }) {
    return tiltDegreesFromAccelerometer(x, y, z) <= maxTiltDegrees;
  }

  static String cardinalDirectionAr(double bearing) {
    final b = ((bearing % 360) + 360) % 360;
    if (b >= 337.5 || b < 22.5) return 'الشمال';
    if (b < 67.5) return 'الشمال الشرقي';
    if (b < 112.5) return 'الشرق';
    if (b < 157.5) return 'الجنوب الشرقي';
    if (b < 202.5) return 'الجنوب';
    if (b < 247.5) return 'الجنوب الغربي';
    if (b < 292.5) return 'الغرب';
    return 'الشمال الغربي';
  }

  static double _degToRad(double deg) => deg * math.pi / 180.0;
}

// ============================================================================
// 3. Tasbeeh Counter (السبحة الإلكترونية)
// ============================================================================

class TasbeehPhrase {
  const TasbeehPhrase({
    required this.id,
    required this.text,
    required this.defaultTarget,
    this.isCustom = false,
  });

  final String id;
  final String text;
  final int defaultTarget;
  final bool isCustom;

  Map<String, dynamic> toJson() => {
        'id': id,
        'text': text,
        'defaultTarget': defaultTarget,
        'isCustom': isCustom,
      };

  factory TasbeehPhrase.fromJson(Map<String, dynamic> json) {
    return TasbeehPhrase(
      id: json['id'] as String? ?? 'custom',
      text: json['text'] as String? ?? '',
      defaultTarget: (json['defaultTarget'] as num?)?.toInt() ?? 33,
      isCustom: json['isCustom'] as bool? ?? false,
    );
  }
}

class TasbeehState {
  const TasbeehState({
    required this.phrases,
    required this.selectedPhraseId,
    required this.count,
    required this.target,
    required this.rounds,
    required this.hapticEnabled,
    required this.soundEnabled,
    required this.dailyCounts,
    required this.totalAllTime,
  });

  final List<TasbeehPhrase> phrases;
  final String selectedPhraseId;
  final int count;
  final int target;
  final int rounds;
  final bool hapticEnabled;
  final bool soundEnabled;
  final Map<String, int> dailyCounts;
  final int totalAllTime;

  static const List<TasbeehPhrase> builtInPhrases = [
    TasbeehPhrase(id: 'subhanallah', text: 'سُبْحَانَ اللَّهِ', defaultTarget: 33),
    TasbeehPhrase(id: 'alhamdulillah', text: 'الْحَمْدُ لِلَّهِ', defaultTarget: 33),
    TasbeehPhrase(id: 'allahuakbar', text: 'اللَّهُ أَكْبَرُ', defaultTarget: 34),
    TasbeehPhrase(
      id: 'tahlil',
      text: 'لَا إِلَهَ إِلَّا اللَّهُ وَحْدَهُ لَا شَرِيكَ لَهُ',
      defaultTarget: 100,
    ),
    TasbeehPhrase(
      id: 'istighfar',
      text: 'أَسْتَغْفِرُ اللَّهَ الْعَظِيمَ وَأَتُوبُ إِلَيْهِ',
      defaultTarget: 100,
    ),
    TasbeehPhrase(
      id: 'subhan_wabihamdihi',
      text: 'سُبْحَانَ اللَّهِ وَبِحَمْدِهِ',
      defaultTarget: 100,
    ),
    TasbeehPhrase(
      id: 'salawat',
      text: 'اللَّهُمَّ صَلِّ وَسَلِّمْ عَلَى نَبِيِّنَا مُحَمَّدٍ',
      defaultTarget: 100,
    ),
    TasbeehPhrase(
      id: 'hawqala',
      text: 'لَا حَوْلَ وَلَا قُوَّةَ إِلَّا بِاللَّهِ',
      defaultTarget: 33,
    ),
  ];

  factory TasbeehState.defaults() => const TasbeehState(
        phrases: builtInPhrases,
        selectedPhraseId: 'subhanallah',
        count: 0,
        target: 33,
        rounds: 0,
        hapticEnabled: true,
        soundEnabled: false,
        dailyCounts: {},
        totalAllTime: 0,
      );

  TasbeehPhrase get activePhrase => phrases.firstWhere(
        (p) => p.id == selectedPhraseId,
        orElse: () => phrases.first,
      );

  static String dayKey(DateTime day) => ArabicUtils.formatDayKey(day);

  int countForDay(DateTime day) => dailyCounts[dayKey(day)] ?? 0;

  TasbeehState copyWith({
    List<TasbeehPhrase>? phrases,
    String? selectedPhraseId,
    int? count,
    int? target,
    int? rounds,
    bool? hapticEnabled,
    bool? soundEnabled,
    Map<String, int>? dailyCounts,
    int? totalAllTime,
  }) {
    return TasbeehState(
      phrases: phrases ?? this.phrases,
      selectedPhraseId: selectedPhraseId ?? this.selectedPhraseId,
      count: count ?? this.count,
      target: target ?? this.target,
      rounds: rounds ?? this.rounds,
      hapticEnabled: hapticEnabled ?? this.hapticEnabled,
      soundEnabled: soundEnabled ?? this.soundEnabled,
      dailyCounts: dailyCounts ?? this.dailyCounts,
      totalAllTime: totalAllTime ?? this.totalAllTime,
    );
  }

  String toJsonString() {
    return jsonEncode({
      'customPhrases': phrases
          .where((p) => p.isCustom)
          .map((p) => p.toJson())
          .toList(growable: false),
      'selectedPhraseId': selectedPhraseId,
      'count': count,
      'target': target,
      'rounds': rounds,
      'hapticEnabled': hapticEnabled,
      'soundEnabled': soundEnabled,
      'dailyCounts': dailyCounts,
      'totalAllTime': totalAllTime,
    });
  }

  factory TasbeehState.fromJsonString(String? raw) {
    if (raw == null || raw.trim().isEmpty) return TasbeehState.defaults();
    try {
      final map = jsonDecode(raw) as Map<String, dynamic>;
      final custom = (map['customPhrases'] as List<dynamic>? ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(TasbeehPhrase.fromJson)
          .where((p) => p.text.trim().isNotEmpty)
          .toList(growable: false);
      final allPhrases = [...builtInPhrases, ...custom];
      final rawDaily = map['dailyCounts'] as Map<String, dynamic>? ?? const {};
      final daily = <String, int>{};
      for (final e in rawDaily.entries) {
        final v = (e.value as num?)?.toInt() ?? 0;
        if (v > 0) daily[e.key] = v;
      }
      final selectedId = map['selectedPhraseId'] as String? ?? 'subhanallah';
      final validSelected = allPhrases.any((p) => p.id == selectedId)
          ? selectedId
          : allPhrases.first.id;
      return TasbeehState(
        phrases: allPhrases,
        selectedPhraseId: validSelected,
        count: ((map['count'] as num?)?.toInt() ?? 0).clamp(0, 999999),
        target: ((map['target'] as num?)?.toInt() ?? 33).clamp(1, 10000),
        rounds: ((map['rounds'] as num?)?.toInt() ?? 0).clamp(0, 999999),
        hapticEnabled: map['hapticEnabled'] as bool? ?? true,
        soundEnabled: map['soundEnabled'] as bool? ?? false,
        dailyCounts: daily,
        totalAllTime: ((map['totalAllTime'] as num?)?.toInt() ?? 0).clamp(0, 99999999),
      );
    } catch (_) {
      return TasbeehState.defaults();
    }
  }
}

// ============================================================================
// 4. Prayer Tracker Analytics
// ============================================================================

abstract final class PrayerTrackerStats {
  static String dateKey(DateTime day) => ArabicUtils.formatDayKey(day);

  static String entryKey(DateTime day, FardPrayer prayer) {
    return '${dateKey(day)}:${prayer.key}';
  }

  static int dayCount(DateTime day, Set<String> log) {
    var count = 0;
    for (final p in FardPrayer.values) {
      if (log.contains(entryKey(day, p))) count++;
    }
    return count;
  }

  static bool isFullDay(DateTime day, Set<String> log) {
    return dayCount(day, log) == FardPrayer.values.length;
  }

  /// Active consecutive 5/5 full-day streak.
  /// If today is already 5/5, includes today; otherwise counts backwards from yesterday
  /// so an active streak does not prematurely reset before Isha.
  static int currentFullDayStreak(DateTime today, Set<String> log) {
    final base = DateTime(today.year, today.month, today.day);
    var cursor = isFullDay(base, log)
        ? base
        : base.subtract(const Duration(days: 1));
    var streak = 0;
    while (isFullDay(cursor, log)) {
      streak++;
      cursor = cursor.subtract(const Duration(days: 1));
    }
    return streak;
  }

  /// Counts total logged prayers across the last [days] days (including [today]).
  static int countInLastDays(DateTime today, int days, Set<String> log) {
    final base = DateTime(today.year, today.month, today.day);
    var total = 0;
    for (var i = 0; i < days; i++) {
      total += dayCount(base.subtract(Duration(days: i)), log);
    }
    return total;
  }

  /// Completion fraction in `[0.0, 1.0]` over the last [days] days (5 prayers/day).
  static double completionRate(DateTime today, int days, Set<String> log) {
    if (days <= 0) return 0.0;
    final totalPossible = days * FardPrayer.values.length;
    return (countInLastDays(today, days, log) / totalPossible).clamp(0.0, 1.0);
  }

  static int fullDaysInLast(DateTime today, int days, Set<String> log) {
    final base = DateTime(today.year, today.month, today.day);
    var full = 0;
    for (var i = 0; i < days; i++) {
      if (isFullDay(base.subtract(Duration(days: i)), log)) full++;
    }
    return full;
  }
}

// ============================================================================
// 5. Azkar & Salawat Reminders Settings + Scheduler
// ============================================================================

class AzkarRemindersSettings {
  const AzkarRemindersSettings({
    required this.morningEnabled,
    required this.morningAfterFajrMin,
    required this.eveningEnabled,
    required this.eveningAfterAsrMin,
    required this.sleepEnabled,
    required this.sleepHour,
    required this.sleepMinute,
    required this.salawatEnabled,
    required this.salawatIntervalHours,
    required this.salawatStartHour,
    required this.salawatEndHour,
  });

  final bool morningEnabled;
  final int morningAfterFajrMin;
  final bool eveningEnabled;
  final int eveningAfterAsrMin;
  final bool sleepEnabled;
  final int sleepHour;
  final int sleepMinute;
  final bool salawatEnabled;
  final int salawatIntervalHours;
  final int salawatStartHour;
  final int salawatEndHour;

  factory AzkarRemindersSettings.defaults() => const AzkarRemindersSettings(
        morningEnabled: true,
        morningAfterFajrMin: 20,
        eveningEnabled: true,
        eveningAfterAsrMin: 20,
        sleepEnabled: true,
        sleepHour: 22,
        sleepMinute: 30,
        salawatEnabled: true,
        salawatIntervalHours: 2,
        salawatStartHour: 8,
        salawatEndHour: 22,
      );

  AzkarRemindersSettings copyWith({
    bool? morningEnabled,
    int? morningAfterFajrMin,
    bool? eveningEnabled,
    int? eveningAfterAsrMin,
    bool? sleepEnabled,
    int? sleepHour,
    int? sleepMinute,
    bool? salawatEnabled,
    int? salawatIntervalHours,
    int? salawatStartHour,
    int? salawatEndHour,
  }) {
    return AzkarRemindersSettings(
      morningEnabled: morningEnabled ?? this.morningEnabled,
      morningAfterFajrMin: morningAfterFajrMin ?? this.morningAfterFajrMin,
      eveningEnabled: eveningEnabled ?? this.eveningEnabled,
      eveningAfterAsrMin: eveningAfterAsrMin ?? this.eveningAfterAsrMin,
      sleepEnabled: sleepEnabled ?? this.sleepEnabled,
      sleepHour: sleepHour ?? this.sleepHour,
      sleepMinute: sleepMinute ?? this.sleepMinute,
      salawatEnabled: salawatEnabled ?? this.salawatEnabled,
      salawatIntervalHours: salawatIntervalHours ?? this.salawatIntervalHours,
      salawatStartHour: salawatStartHour ?? this.salawatStartHour,
      salawatEndHour: salawatEndHour ?? this.salawatEndHour,
    );
  }

  String toJsonString() => jsonEncode({
        'morningEnabled': morningEnabled,
        'morningAfterFajrMin': morningAfterFajrMin,
        'eveningEnabled': eveningEnabled,
        'eveningAfterAsrMin': eveningAfterAsrMin,
        'sleepEnabled': sleepEnabled,
        'sleepHour': sleepHour,
        'sleepMinute': sleepMinute,
        'salawatEnabled': salawatEnabled,
        'salawatIntervalHours': salawatIntervalHours,
        'salawatStartHour': salawatStartHour,
        'salawatEndHour': salawatEndHour,
      });

  factory AzkarRemindersSettings.fromJsonString(String? raw) {
    if (raw == null || raw.trim().isEmpty) {
      return AzkarRemindersSettings.defaults();
    }
    try {
      final m = jsonDecode(raw) as Map<String, dynamic>;
      return AzkarRemindersSettings(
        morningEnabled: m['morningEnabled'] as bool? ?? true,
        morningAfterFajrMin:
            ((m['morningAfterFajrMin'] as num?)?.toInt() ?? 20).clamp(0, 120),
        eveningEnabled: m['eveningEnabled'] as bool? ?? true,
        eveningAfterAsrMin:
            ((m['eveningAfterAsrMin'] as num?)?.toInt() ?? 20).clamp(0, 120),
        sleepEnabled: m['sleepEnabled'] as bool? ?? true,
        sleepHour: ((m['sleepHour'] as num?)?.toInt() ?? 22).clamp(0, 23),
        sleepMinute: ((m['sleepMinute'] as num?)?.toInt() ?? 30).clamp(0, 59),
        salawatEnabled: m['salawatEnabled'] as bool? ?? true,
        salawatIntervalHours:
            ((m['salawatIntervalHours'] as num?)?.toInt() ?? 2).clamp(1, 12),
        salawatStartHour:
            ((m['salawatStartHour'] as num?)?.toInt() ?? 8).clamp(0, 23),
        salawatEndHour:
            ((m['salawatEndHour'] as num?)?.toInt() ?? 22).clamp(0, 23),
      );
    } catch (_) {
      return AzkarRemindersSettings.defaults();
    }
  }
}

class ScheduledReminderEvent {
  const ScheduledReminderEvent({
    required this.id,
    required this.kind,
    required this.title,
    required this.body,
    required this.when,
  });

  final int id;
  final String kind; // 'morning' | 'evening' | 'sleep' | 'salawat'
  final String title;
  final String body;
  final DateTime when;

  Map<String, dynamic> toMap() => {
        'id': id,
        'kind': kind,
        'title': title,
        'body': body,
        'epochMs': when.millisecondsSinceEpoch,
      };
}

class AzkarReminderScheduler {
  const AzkarReminderScheduler({
    this.prayerService = const PrayerTimesService(),
  });

  final PrayerTimesService prayerService;

  /// Builds future reminder events for the next [days] days (default 7).
  List<ScheduledReminderEvent> buildSchedule({
    required DateTime now,
    required PrayerSettings prayerSettings,
    required AzkarRemindersSettings reminderSettings,
    int days = 7,
  }) {
    final events = <ScheduledReminderEvent>[];
    final today = DateTime(now.year, now.month, now.day);

    for (var d = 0; d < days; d++) {
      final day = today.add(Duration(days: d));
      final schedule = prayerService.computeDay(day, prayerSettings);
      final daySeed = (day.year % 100) * 10000 + day.month * 100 + day.day;

      if (reminderSettings.morningEnabled) {
        final t = schedule
            .timeFor(FardPrayer.fajr)
            .add(Duration(minutes: reminderSettings.morningAfterFajrMin));
        if (t.isAfter(now)) {
          events.add(
            ScheduledReminderEvent(
              id: 70000000 + daySeed * 100 + 1,
              kind: 'morning',
              title: 'أذكار الصباح',
              body: 'حان وقت أذكار الصباح — حصّن يومك بذكر الله.',
              when: t,
            ),
          );
        }
      }

      if (reminderSettings.eveningEnabled) {
        final t = schedule
            .timeFor(FardPrayer.asr)
            .add(Duration(minutes: reminderSettings.eveningAfterAsrMin));
        if (t.isAfter(now)) {
          events.add(
            ScheduledReminderEvent(
              id: 70000000 + daySeed * 100 + 2,
              kind: 'evening',
              title: 'أذكار المساء',
              body: 'حان وقت أذكار المساء — طمأنينة وحفظٌ بإذن الله.',
              when: t,
            ),
          );
        }
      }

      if (reminderSettings.sleepEnabled) {
        final t = DateTime(
          day.year,
          day.month,
          day.day,
          reminderSettings.sleepHour,
          reminderSettings.sleepMinute,
        );
        if (t.isAfter(now)) {
          events.add(
            ScheduledReminderEvent(
              id: 70000000 + daySeed * 100 + 3,
              kind: 'sleep',
              title: 'أذكار النوم',
              body: 'اختم يومك بأذكار النوم وقراءة المعوذات وآية الكرسي.',
              when: t,
            ),
          );
        }
      }

      if (reminderSettings.salawatEnabled) {
        final interval = reminderSettings.salawatIntervalHours.clamp(1, 12);
        final startH = reminderSettings.salawatStartHour;
        final endH = reminderSettings.salawatEndHour;
        var slot = 0;
        if (startH <= endH) {
          for (var h = startH; h <= endH; h += interval) {
            final t = DateTime(day.year, day.month, day.day, h, 0);
            slot++;
            if (t.isAfter(now)) {
              events.add(
                ScheduledReminderEvent(
                  id: 70000000 + daySeed * 100 + 10 + slot,
                  kind: 'salawat',
                  title: 'صلّ على النبي ﷺ',
                  body: 'اللَّهُمَّ صَلِّ وَسَلِّمْ وَبَارِكْ عَلَى نَبِيِّنَا مُحَمَّدٍ.',
                  when: t,
                ),
              );
            }
          }
        }
      }
    }

    events.sort((a, b) => a.when.compareTo(b.when));
    return events;
  }
}
