import 'dart:convert';

enum FardPrayer {
  fajr('fajr', 'الفجر', 20, 1),
  dhuhr('dhuhr', 'الظهر', 15, 2),
  asr('asr', 'العصر', 15, 3),
  maghrib('maghrib', 'المغرب', 10, 4),
  isha('isha', 'العشاء', 15, 5);

  const FardPrayer(this.key, this.titleAr, this.defaultIqamaMin, this.index1);
  final String key;
  final String titleAr;
  final int defaultIqamaMin;
  final int index1;

  static FardPrayer fromKey(String key) {
    return FardPrayer.values.firstWhere(
      (p) => p.key == key,
      orElse: () => FardPrayer.fajr,
    );
  }
}

enum PrayerCalcMethod {
  egyptian('egyptian', 'الهيئة المصرية العامة للمساحة (١٩.٥° / ١٧.٥°)'),
  ummAlQura('ummAlQura', 'تقويم أم القرى — مكة المكرمة (١٨.٥° / ٩٠ د)'),
  muslimWorldLeague('muslimWorldLeague', 'رابطة العالم الإسلامي (١٨° / ١٧°)'),
  karachi('karachi', 'جامعة العلوم الإسلامية بكراتشي (١٨° / ١٨°)'),
  dubai('dubai', 'دبي / الإمارات (١٨.٢° / ١٨.٢°)'),
  qatar('qatar', 'تقويم قطر (١٨° / ٩٠ د)'),
  kuwait('kuwait', 'الكويت (١٨° / ١٧.٥°)'),
  northAmerica('northAmerica', 'أمريكا الشمالية ISNA (١٥° / ١٥°)'),
  moonsightingCommittee('moonsightingCommittee', 'لجنة تحري الهلال (١٨° / ١٨°)');

  const PrayerCalcMethod(this.key, this.titleAr);
  final String key;
  final String titleAr;

  static PrayerCalcMethod fromKey(String? key) {
    return PrayerCalcMethod.values.firstWhere(
      (m) => m.key == key,
      orElse: () => PrayerCalcMethod.egyptian,
    );
  }
}

enum AsrMadhab {
  shafi('shafi', 'الشافعي / المالكي / الحنبلي (المعتاد في مصر)'),
  hanafi('hanafi', 'الحنفي (تأخير العصر)');

  const AsrMadhab(this.key, this.titleAr);
  final String key;
  final String titleAr;

  static AsrMadhab fromKey(String? key) =>
      key == 'hanafi' ? AsrMadhab.hanafi : AsrMadhab.shafi;
}

enum HighLatRuleOption {
  middleOfTheNight('middleOfTheNight', 'منتصف الليل'),
  seventhOfTheNight('seventhOfTheNight', 'سُبع الليل'),
  twilightAngle('twilightAngle', 'زاوية الشفق');

  const HighLatRuleOption(this.key, this.titleAr);
  final String key;
  final String titleAr;

  static HighLatRuleOption fromKey(String? key) {
    return HighLatRuleOption.values.firstWhere(
      (r) => r.key == key,
      orElse: () => HighLatRuleOption.middleOfTheNight,
    );
  }
}

enum AdhanSoundOption {
  adhanMakkah('adhan_makkah', 'أذان الحرم المكي — الشيخ علي ملا', 'أذان كامل · ٤:٠٢ د'),
  adhanAlafasy('adhan_alafasy', 'أذان الشيخ مشاري العفاسي', 'أذان كامل · ٣:٠٧ د'),
  adhanFull('adhan_full', 'الأذان الكلاسيكي', 'أذان كامل · ٢:٣٤ د'),
  iqamaShort1('iqama_short_1', 'أذان الإقامة ١ (قصير)', 'إقامة بصوت مؤذن · ٠:٢٩ د'),
  iqamaShort2('iqama_short_2', 'أذان الإقامة ٢', 'إقامة بصوت مؤذن · ٠:٤٣ د'),
  iqamaChime('iqama_chime', 'نغمة الإقامة الهادئة', 'تنبيه هادئ · ٠:٠٦ د');

  const AdhanSoundOption(this.key, this.titleAr, this.subtitleAr);
  final String key;
  final String titleAr;
  final String subtitleAr;

  static const List<AdhanSoundOption> adhanChoices = [
    adhanMakkah,
    adhanAlafasy,
    adhanFull,
    iqamaShort1,
    iqamaShort2,
  ];

  static const List<AdhanSoundOption> iqamaChoices = [
    iqamaChime,
    iqamaShort1,
    iqamaShort2,
  ];

  static String migrateLegacyKey(String? raw, {required String fallback}) {
    if (raw == null || raw.isEmpty) return fallback;
    if (raw == 'adhan_short') return iqamaShort1.key;
    for (final s in AdhanSoundOption.values) {
      if (s.key == raw) return s.key;
    }
    return fallback;
  }

  static AdhanSoundOption fromKey(String? key) {
    final normalized = migrateLegacyKey(key, fallback: adhanFull.key);
    return AdhanSoundOption.values.firstWhere(
      (s) => s.key == normalized,
      orElse: () => AdhanSoundOption.adhanFull,
    );
  }
}

class PerPrayerConfig {
  const PerPrayerConfig({
    this.adhanEnabled = true,
    this.iqamaEnabled = true,
    required this.iqamaOffsetMin,
    this.preAdhanEnabled = false,
    this.preAdhanOffsetMin = 10,
    this.minuteAdjustment = 0,
    this.adhanSound = 'adhan_full',
    this.iqamaSound = 'iqama_chime',
  });

  factory PerPrayerConfig.defaultsFor(FardPrayer prayer) {
    return PerPrayerConfig(iqamaOffsetMin: prayer.defaultIqamaMin);
  }

  factory PerPrayerConfig.fromJson(
    Map<String, dynamic> json,
    FardPrayer prayer,
  ) {
    return PerPrayerConfig(
      adhanEnabled: json['adhanEnabled'] as bool? ?? true,
      iqamaEnabled: json['iqamaEnabled'] as bool? ?? true,
      iqamaOffsetMin:
          (json['iqamaOffsetMin'] as num?)?.toInt() ?? prayer.defaultIqamaMin,
      preAdhanEnabled: json['preAdhanEnabled'] as bool? ?? false,
      preAdhanOffsetMin: (json['preAdhanOffsetMin'] as num?)?.toInt() ?? 10,
      minuteAdjustment: (json['minuteAdjustment'] as num?)?.toInt() ?? 0,
      adhanSound: AdhanSoundOption.migrateLegacyKey(
        json['adhanSound'] as String?,
        fallback: AdhanSoundOption.adhanFull.key,
      ),
      iqamaSound: AdhanSoundOption.migrateLegacyKey(
        json['iqamaSound'] as String?,
        fallback: AdhanSoundOption.iqamaChime.key,
      ),
    );
  }

  final bool adhanEnabled;
  final bool iqamaEnabled;
  final int iqamaOffsetMin;
  final bool preAdhanEnabled;
  final int preAdhanOffsetMin;
  final int minuteAdjustment;
  final String adhanSound;
  final String iqamaSound;

  PerPrayerConfig copyWith({
    bool? adhanEnabled,
    bool? iqamaEnabled,
    int? iqamaOffsetMin,
    bool? preAdhanEnabled,
    int? preAdhanOffsetMin,
    int? minuteAdjustment,
    String? adhanSound,
    String? iqamaSound,
  }) {
    return PerPrayerConfig(
      adhanEnabled: adhanEnabled ?? this.adhanEnabled,
      iqamaEnabled: iqamaEnabled ?? this.iqamaEnabled,
      iqamaOffsetMin: iqamaOffsetMin ?? this.iqamaOffsetMin,
      preAdhanEnabled: preAdhanEnabled ?? this.preAdhanEnabled,
      preAdhanOffsetMin: preAdhanOffsetMin ?? this.preAdhanOffsetMin,
      minuteAdjustment: minuteAdjustment ?? this.minuteAdjustment,
      adhanSound: adhanSound ?? this.adhanSound,
      iqamaSound: iqamaSound ?? this.iqamaSound,
    );
  }

  Map<String, dynamic> toJson() => {
        'adhanEnabled': adhanEnabled,
        'iqamaEnabled': iqamaEnabled,
        'iqamaOffsetMin': iqamaOffsetMin,
        'preAdhanEnabled': preAdhanEnabled,
        'preAdhanOffsetMin': preAdhanOffsetMin,
        'minuteAdjustment': minuteAdjustment,
        'adhanSound': adhanSound,
        'iqamaSound': iqamaSound,
      };
}

enum AdhanDisplayStyle {
  fullscreen('fullscreen', 'شاشة كاملة'),
  banner('banner', 'إشعار علوي');

  const AdhanDisplayStyle(this.key, this.titleAr);
  final String key;
  final String titleAr;

  static AdhanDisplayStyle fromKey(String? key) {
    return AdhanDisplayStyle.values.firstWhere(
      (s) => s.key == key,
      orElse: () => AdhanDisplayStyle.fullscreen,
    );
  }
}

/// Controls how Adhan audio behaves when the phone is on Silent, Vibrate, or DND.
enum AdhanAudioMode {
  respectSilent('respect_silent', 'يحترم الصامت'),
  fajrAlarmOnly('fajr_alarm_only', 'الفجر فقط كمنبّه'),
  alwaysAlarm('always_alarm', 'كمنبّه للكل');

  const AdhanAudioMode(this.key, this.titleAr);
  final String key;
  final String titleAr;

  static AdhanAudioMode fromKey(String? key) {
    return AdhanAudioMode.values.firstWhere(
      (m) => m.key == key,
      orElse: () => AdhanAudioMode.respectSilent,
    );
  }
}

class PrayerSettings {
  const PrayerSettings({
    this.cityId = 'eg_cairo',
    this.cityName = 'القاهرة',
    this.countryName = 'مصر',
    this.latitude = 30.0444,
    this.longitude = 31.2357,
    this.useGps = false,
    this.method = PrayerCalcMethod.egyptian,
    this.madhab = AsrMadhab.shafi,
    this.highLatRule = HighLatRuleOption.middleOfTheNight,
    this.dstOffsetHours = 0,
    this.hijriOffsetDays = 0,
    this.countdownNotifEnabled = true,
    this.adhanDisplayStyle = AdhanDisplayStyle.fullscreen,
    this.adhanAudioMode = AdhanAudioMode.respectSilent,
    required this.prayers,
  });

  factory PrayerSettings.defaults() {
    return PrayerSettings(
      prayers: {
        for (final p in FardPrayer.values) p: PerPrayerConfig.defaultsFor(p),
      },
    );
  }

  factory PrayerSettings.fromJsonString(String? raw) {
    if (raw == null || raw.isEmpty) return PrayerSettings.defaults();
    try {
      final map = jsonDecode(raw) as Map<String, dynamic>;
      final rawPrayers = map['prayers'] as Map<String, dynamic>? ?? const {};
      final prayers = <FardPrayer, PerPrayerConfig>{
        for (final p in FardPrayer.values)
          p: rawPrayers[p.key] is Map<String, dynamic>
              ? PerPrayerConfig.fromJson(
                  rawPrayers[p.key] as Map<String, dynamic>,
                  p,
                )
              : PerPrayerConfig.defaultsFor(p),
      };
      return PrayerSettings(
        cityId: map['cityId'] as String? ?? 'eg_cairo',
        cityName: map['cityName'] as String? ?? 'القاهرة',
        countryName: map['countryName'] as String? ?? 'مصر',
        latitude: (map['lat'] as num?)?.toDouble() ?? 30.0444,
        longitude: (map['lng'] as num?)?.toDouble() ?? 31.2357,
        useGps: map['useGps'] as bool? ?? false,
        method: PrayerCalcMethod.fromKey(map['method'] as String?),
        madhab: AsrMadhab.fromKey(map['madhab'] as String?),
        highLatRule: HighLatRuleOption.fromKey(map['highLatRule'] as String?),
        dstOffsetHours: (map['dstOffsetHours'] as num?)?.toInt() ?? 0,
        hijriOffsetDays: (map['hijriOffsetDays'] as num?)?.toInt() ?? 0,
        countdownNotifEnabled: map['countdownNotifEnabled'] as bool? ?? true,
        adhanDisplayStyle:
            AdhanDisplayStyle.fromKey(map['adhanDisplayStyle'] as String?),
        adhanAudioMode:
            AdhanAudioMode.fromKey(map['adhanAudioMode'] as String?),
        prayers: prayers,
      );
    } catch (_) {
      return PrayerSettings.defaults();
    }
  }

  final String cityId;
  final String cityName;
  final String countryName;
  final double latitude;
  final double longitude;
  final bool useGps;
  final PrayerCalcMethod method;
  final AsrMadhab madhab;
  final HighLatRuleOption highLatRule;
  final int dstOffsetHours; // -1, 0, +1 manual DST override
  final int hijriOffsetDays; // -2..+2 manual moon-sighting adjustment
  final bool countdownNotifEnabled;
  final AdhanDisplayStyle adhanDisplayStyle;
  final AdhanAudioMode adhanAudioMode;
  final Map<FardPrayer, PerPrayerConfig> prayers;

  PerPrayerConfig configFor(FardPrayer prayer) =>
      prayers[prayer] ?? PerPrayerConfig.defaultsFor(prayer);

  /// Returns the shared Adhan sound key if all 5 fard prayers use the same
  /// sound, or `null` when customized individually.
  String? get uniformAdhanSound {
    final first = configFor(FardPrayer.fajr).adhanSound;
    for (final p in FardPrayer.values) {
      if (configFor(p).adhanSound != first) return null;
    }
    return first;
  }

  /// Applies [soundKey] as the Adhan sound for all 5 fard prayers at once.
  PrayerSettings withAllPrayersAdhanSound(String soundKey) {
    final normalized = AdhanSoundOption.migrateLegacyKey(
      soundKey,
      fallback: AdhanSoundOption.adhanFull.key,
    );
    final nextMap = <FardPrayer, PerPrayerConfig>{
      for (final p in FardPrayer.values)
        p: configFor(p).copyWith(adhanSound: normalized),
    };
    return copyWith(prayers: nextMap);
  }

  /// Returns the shared Iqama sound key if all 5 fard prayers use the same
  /// sound, or `null` when customized individually.
  String? get uniformIqamaSound {
    final first = configFor(FardPrayer.fajr).iqamaSound;
    for (final p in FardPrayer.values) {
      if (configFor(p).iqamaSound != first) return null;
    }
    return first;
  }

  /// Applies [soundKey] as the Iqama sound for all 5 fard prayers at once.
  PrayerSettings withAllPrayersIqamaSound(String soundKey) {
    final normalized = AdhanSoundOption.migrateLegacyKey(
      soundKey,
      fallback: AdhanSoundOption.iqamaChime.key,
    );
    final nextMap = <FardPrayer, PerPrayerConfig>{
      for (final p in FardPrayer.values)
        p: configFor(p).copyWith(iqamaSound: normalized),
    };
    return copyWith(prayers: nextMap);
  }

  PrayerSettings copyWith({
    String? cityId,
    String? cityName,
    String? countryName,
    double? latitude,
    double? longitude,
    bool? useGps,
    PrayerCalcMethod? method,
    AsrMadhab? madhab,
    HighLatRuleOption? highLatRule,
    int? dstOffsetHours,
    int? hijriOffsetDays,
    bool? countdownNotifEnabled,
    AdhanDisplayStyle? adhanDisplayStyle,
    AdhanAudioMode? adhanAudioMode,
    Map<FardPrayer, PerPrayerConfig>? prayers,
  }) {
    return PrayerSettings(
      cityId: cityId ?? this.cityId,
      cityName: cityName ?? this.cityName,
      countryName: countryName ?? this.countryName,
      latitude: latitude ?? this.latitude,
      longitude: longitude ?? this.longitude,
      useGps: useGps ?? this.useGps,
      method: method ?? this.method,
      madhab: madhab ?? this.madhab,
      highLatRule: highLatRule ?? this.highLatRule,
      dstOffsetHours: dstOffsetHours ?? this.dstOffsetHours,
      hijriOffsetDays: hijriOffsetDays ?? this.hijriOffsetDays,
      countdownNotifEnabled:
          countdownNotifEnabled ?? this.countdownNotifEnabled,
      adhanDisplayStyle: adhanDisplayStyle ?? this.adhanDisplayStyle,
      adhanAudioMode: adhanAudioMode ?? this.adhanAudioMode,
      prayers: prayers ?? this.prayers,
    );
  }

  PrayerSettings updatePrayer(
    FardPrayer prayer,
    PerPrayerConfig Function(PerPrayerConfig current) updater,
  ) {
    final nextMap = Map<FardPrayer, PerPrayerConfig>.from(prayers);
    nextMap[prayer] = updater(configFor(prayer));
    return copyWith(prayers: nextMap);
  }

  Map<String, dynamic> toJsonMap() => {
        'cityId': cityId,
        'cityName': cityName,
        'countryName': countryName,
        'lat': latitude,
        'lng': longitude,
        'useGps': useGps,
        'method': method.key,
        'madhab': madhab.key,
        'highLatRule': highLatRule.key,
        'dstOffsetHours': dstOffsetHours,
        'hijriOffsetDays': hijriOffsetDays,
        'countdownNotifEnabled': countdownNotifEnabled,
        'adhanDisplayStyle': adhanDisplayStyle.key,
        'adhanAudioMode': adhanAudioMode.key,
        'prayers': {
          for (final entry in prayers.entries)
            entry.key.key: entry.value.toJson(),
        },
      };

  String toJsonString() => jsonEncode(toJsonMap());
}

class CityOption {
  const CityOption({
    required this.id,
    required this.name,
    required this.country,
    required this.lat,
    required this.lng,
  });

  factory CityOption.fromJson(Map<String, dynamic> json) {
    return CityOption(
      id: json['id'] as String,
      name: json['name'] as String,
      country: json['country'] as String,
      lat: (json['lat'] as num).toDouble(),
      lng: (json['lng'] as num).toDouble(),
    );
  }

  final String id;
  final String name;
  final String country;
  final double lat;
  final double lng;

  String get displayLabel => '$name، $country';
}

enum AlarmEventType {
  preAdhan('PRE_ADHAN'),
  adhan('ADHAN'),
  iqama('IQAMA');

  const AlarmEventType(this.wireName);
  final String wireName;
}

class ScheduledAlarmItem {
  const ScheduledAlarmItem({
    required this.id,
    required this.type,
    required this.prayer,
    required this.time,
    required this.soundId,
  });

  final int id;
  final AlarmEventType type;
  final FardPrayer prayer;
  final DateTime time; // UTC or local DateTime representing exact epoch instant
  final String soundId;

  Map<String, dynamic> toWireMap() => {
        'id': id,
        'type': type.wireName,
        'prayer': prayer.key,
        'prayerTitleAr': prayer.titleAr,
        'epochMs': time.millisecondsSinceEpoch,
        'sound': soundId,
      };
}

class DailyPrayerSchedule {
  const DailyPrayerSchedule({
    required this.day,
    required this.sunrise,
    required this.times,
    required this.hijriDateAr,
    required this.gregorianDateAr,
  });

  final DateTime day;
  final DateTime sunrise;
  final Map<FardPrayer, DateTime> times;
  final String hijriDateAr;
  final String gregorianDateAr;

  DateTime timeFor(FardPrayer prayer) => times[prayer]!;
}

class NextPrayerInfo {
  const NextPrayerInfo({
    required this.prayer,
    required this.time,
    required this.remaining,
    required this.isTomorrow,
  });

  final FardPrayer prayer;
  final DateTime time;
  final Duration remaining;
  final bool isTomorrow;
}

class ReminderDiagnosticStatus {
  const ReminderDiagnosticStatus({
    this.locationSet = true,
    this.notificationsAllowed = true,
    this.exactAlarmsAllowed = true,
    this.fullScreenIntentAllowed = true,
    this.batteryOptimizationDisabled = false,
    this.alarmVolumeOk = true,
    this.alarmVolumePercent = 80,
    this.manufacturer = 'Android',
    this.scheduledCount = 0,
  });

  factory ReminderDiagnosticStatus.fromMap(Map<Object?, Object?> map) {
    return ReminderDiagnosticStatus(
      locationSet: map['locationSet'] as bool? ?? true,
      notificationsAllowed: map['notificationsAllowed'] as bool? ?? true,
      exactAlarmsAllowed: map['exactAlarmsAllowed'] as bool? ?? true,
      fullScreenIntentAllowed: map['fullScreenIntentAllowed'] as bool? ?? true,
      batteryOptimizationDisabled:
          map['batteryOptimizationDisabled'] as bool? ?? false,
      alarmVolumeOk: map['alarmVolumeOk'] as bool? ?? true,
      alarmVolumePercent: (map['alarmVolumePercent'] as num?)?.toInt() ?? 80,
      manufacturer: map['manufacturer'] as String? ?? 'Android',
      scheduledCount: (map['scheduledCount'] as num?)?.toInt() ?? 0,
    );
  }

  final bool locationSet;
  final bool notificationsAllowed;
  final bool exactAlarmsAllowed;
  final bool fullScreenIntentAllowed;
  final bool batteryOptimizationDisabled;
  final bool alarmVolumeOk;
  final int alarmVolumePercent;
  final String manufacturer;
  final int scheduledCount;

  bool get allHealthy =>
      locationSet &&
      notificationsAllowed &&
      exactAlarmsAllowed &&
      fullScreenIntentAllowed &&
      batteryOptimizationDisabled &&
      alarmVolumeOk;

  int get issueCount {
    var count = 0;
    if (!locationSet) count++;
    if (!notificationsAllowed) count++;
    if (!exactAlarmsAllowed) count++;
    if (!fullScreenIntentAllowed) count++;
    if (!batteryOptimizationDisabled) count++;
    if (!alarmVolumeOk) count++;
    return count;
  }
}
