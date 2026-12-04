import 'dart:async';
import 'dart:convert';

import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geolocator/geolocator.dart';
import 'package:permission_handler/permission_handler.dart';

import '../../core/storage/theme_provider.dart';
import '../../core/utils/arabic_utils.dart';
import 'adhan_bridge.dart';
import 'alarm_scheduler.dart';
import 'prayer_models.dart';
import 'prayer_times_service.dart';

final prayerTimesServiceProvider = Provider<PrayerTimesService>((ref) {
  return const PrayerTimesService();
});

final alarmSchedulerProvider = Provider<AlarmScheduler>((ref) {
  return const AlarmScheduler();
});

final adhanBridgeProvider = Provider<AdhanBridgeClient>((ref) {
  return const AdhanBridgeClient();
});

/// Emits the current DateTime every second for isolated live countdown widgets.
/// Uses an explicit Timer cancelled synchronously in ref.onDispose (zero timer leaks).
final liveClockProvider = StreamProvider.autoDispose<DateTime>((ref) {
  final controller = StreamController<DateTime>();
  controller.add(DateTime.now());
  final timer = Timer.periodic(const Duration(seconds: 1), (_) {
    if (!controller.isClosed) {
      controller.add(DateTime.now());
    }
  });
  ref.onDispose(() {
    timer.cancel();
    controller.close();
  });
  return controller.stream;
});

/// Emits the current DateTime truncated to the minute via Riverpod `select`.
/// Reuses `liveClockProvider` (zero extra timers) while only rebuilding full screens
/// (Home, PrayerTimes) once per minute instead of every second.
final minuteClockProvider = Provider.autoDispose<DateTime>((ref) {
  return ref.watch(
    liveClockProvider.select((async) {
      final dt = async.value ?? DateTime.now();
      return DateTime(dt.year, dt.month, dt.day, dt.hour, dt.minute);
    }),
  );
});

class PrayerSettingsNotifier extends Notifier<PrayerSettings> {
  static const _prefsKey = 'noor_prayer_settings_v1';

  @override
  PrayerSettings build() {
    final prefs = ref.watch(sharedPreferencesProvider);
    final raw = prefs.getString(_prefsKey);
    final loaded = PrayerSettings.fromJsonString(raw);
    Future.microtask(() async {
      await _syncScheduleToNative(loaded);
      ref.invalidate(reminderStatusProvider);
    });
    return loaded;
  }

  Future<void> updateSettings(PrayerSettings next) async {
    state = next;
    final prefs = ref.read(sharedPreferencesProvider);
    await prefs.setString(_prefsKey, next.toJsonString());
    await _syncScheduleToNative(next);
    ref.invalidate(reminderStatusProvider);
  }

  Future<void> selectCity(CityOption city) async {
    await updateSettings(
      state.copyWith(
        cityId: city.id,
        cityName: city.name,
        countryName: city.country,
        latitude: city.lat,
        longitude: city.lng,
        useGps: false,
      ),
    );
  }

  /// Requests GPS coordinates, checks if location moved > 25 km, and updates settings.
  /// Returns a status message in Arabic.
  Future<String> refreshFromGps() async {
    try {
      final serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) {
        return 'خدمة الموقع (GPS) غير مفعّلة على الهاتف';
      }
      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }
      if (permission == LocationPermission.denied ||
          permission == LocationPermission.deniedForever) {
        return 'لم يتم منح إذن الموقع الجغرافي';
      }

      final pos = await Geolocator.getCurrentPosition();
      final distanceMeters = Geolocator.distanceBetween(
        state.latitude,
        state.longitude,
        pos.latitude,
        pos.longitude,
      );
      final movedOver25Km = distanceMeters > 25000;

      // Snap city display name to nearest city in our offline catalog if within 60 km
      final cities = await ref.read(citiesListProvider.future);
      CityOption? nearest;
      var minDist = double.infinity;
      for (final c in cities) {
        final d = Geolocator.distanceBetween(
          pos.latitude,
          pos.longitude,
          c.lat,
          c.lng,
        );
        if (d < minDist) {
          minDist = d;
          nearest = c;
        }
      }

      final cityLabel = (nearest != null && minDist <= 60000)
          ? nearest.name
          : 'موقعي الحالي (GPS)';
      final countryLabel = (nearest != null && minDist <= 60000)
          ? nearest.country
          : '${pos.latitude.toStringAsFixed(2)}°, ${pos.longitude.toStringAsFixed(2)}°';

      await updateSettings(
        state.copyWith(
          cityId: 'gps_current',
          cityName: cityLabel,
          countryName: countryLabel,
          latitude: pos.latitude,
          longitude: pos.longitude,
          useGps: true,
        ),
      );

      return movedOver25Km
          ? 'المواقيت اتحدثت حسب موقعك الجديد ($cityLabel)'
          : 'تم تحديث الموقع بنجاح ($cityLabel)';
    } catch (_) {
      return 'تعذّر الحصول على إحداثيات GPS حالياً';
    }
  }

  Future<void> resyncAlarmsNow() async {
    await _syncScheduleToNative(state);
    ref.invalidate(reminderStatusProvider);
  }

  Future<void> _syncScheduleToNative(PrayerSettings current) async {
    final scheduler = ref.read(alarmSchedulerProvider);
    final bridge = ref.read(adhanBridgeProvider);
    final events = scheduler.buildSchedule(
      now: DateTime.now(),
      settings: current,
    );
    await bridge.schedule(events: events, settings: current);
  }
}

final prayerSettingsProvider =
    NotifierProvider<PrayerSettingsNotifier, PrayerSettings>(
  PrayerSettingsNotifier.new,
);

/// Tracks prayers marked as prayed ("صلّيت"), keyed as "yyyy-MM-dd:fajr".
class PrayedTrackerNotifier extends Notifier<Set<String>> {
  static const _prefsKey = 'noor_prayed_log_v1';

  @override
  Set<String> build() {
    final prefs = ref.watch(sharedPreferencesProvider);
    final saved = prefs.getStringList(_prefsKey) ?? const <String>[];
    Future.microtask(_consumeNativeLockScreenLogs);
    return saved.toSet();
  }

  static String keyFor(DateTime day, FardPrayer prayer) {
    return '${ArabicUtils.formatDayKey(day)}:${prayer.key}';
  }

  /// Re-syncs any lock-screen or banner `صلّيت ✓` check-ins recorded natively
  /// while the app was backgrounded.
  Future<void> syncFromNative() => _consumeNativeLockScreenLogs();

  Future<void> toggle(DateTime day, FardPrayer prayer) async {
    final k = keyFor(day, prayer);
    final next = Set<String>.from(state);
    if (!next.remove(k)) {
      next.add(k);
    }
    state = next;
    final prefs = ref.read(sharedPreferencesProvider);
    await prefs.setStringList(_prefsKey, next.toList());
  }

  Future<void> _consumeNativeLockScreenLogs() async {
    final bridge = ref.read(adhanBridgeProvider);
    final logs = await bridge.consumePrayedLogs();
    if (logs.isEmpty) return;
    final next = Set<String>.from(state);
    for (final entry in logs) {
      final date = entry['date']?.toString();
      final prayer = entry['prayer']?.toString();
      if (date != null && prayer != null) {
        next.add('$date:$prayer');
      }
    }
    state = next;
    final prefs = ref.read(sharedPreferencesProvider);
    await prefs.setStringList(_prefsKey, next.toList());
  }
}

final prayedTrackerProvider =
    NotifierProvider<PrayedTrackerNotifier, Set<String>>(
  PrayedTrackerNotifier.new,
);

class ReminderStatusNotifier extends AsyncNotifier<ReminderDiagnosticStatus> {
  @override
  Future<ReminderDiagnosticStatus> build() async {
    final bridge = ref.watch(adhanBridgeProvider);
    return bridge.checkStatus();
  }

  Future<void> refreshStatus() async {
    state = const AsyncLoading();
    state = await AsyncValue.guard(() async {
      final bridge = ref.read(adhanBridgeProvider);
      return bridge.checkStatus();
    });
  }

  Future<void> fixItem(String which) async {
    final bridge = ref.read(adhanBridgeProvider);
    if (which == 'notifications') {
      final status = await Permission.notification.request();
      if (!status.isGranted) {
        await bridge.openSettings('notifications');
      }
    } else {
      await bridge.openSettings(which);
    }
    await Future<void>.delayed(const Duration(milliseconds: 600));
    await refreshStatus();
  }
}

final reminderStatusProvider =
    AsyncNotifierProvider<ReminderStatusNotifier, ReminderDiagnosticStatus>(
  ReminderStatusNotifier.new,
);

final citiesListProvider = FutureProvider<List<CityOption>>((ref) async {
  try {
    final raw = await rootBundle.loadString('assets/data/cities.json');
    final list = jsonDecode(raw) as List<dynamic>;
    return list
        .whereType<Map<String, dynamic>>()
        .map(CityOption.fromJson)
        .toList();
  } catch (_) {
    return const [
      CityOption(
        id: 'eg_cairo',
        name: 'القاهرة',
        country: 'مصر',
        lat: 30.0444,
        lng: 31.2357,
      ),
      CityOption(
        id: 'sa_makkah',
        name: 'مكة المكرمة',
        country: 'السعودية',
        lat: 21.4225,
        lng: 39.8262,
      ),
    ];
  }
});
