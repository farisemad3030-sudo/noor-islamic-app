import 'package:flutter/services.dart';

import 'prayer_models.dart';

/// Dart wrapper around MethodChannel('app/adhan').
/// Safely no-ops during widget/unit tests when the native channel is absent.
class AdhanBridgeClient {
  const AdhanBridgeClient();

  static const _channel = MethodChannel('app/adhan');

  Future<int> schedule({
    required List<ScheduledAlarmItem> events,
    required PrayerSettings settings,
  }) async {
    try {
      final count = await _channel.invokeMethod<int>('schedule', {
        'events': events.map((e) => e.toWireMap()).toList(),
        'settings': settings.toJsonMap(),
        'countdownEnabled': settings.countdownNotifEnabled,
      });
      return count ?? events.length;
    } on MissingPluginException {
      return events.length;
    } on PlatformException {
      return 0;
    }
  }

  Future<void> cancelAll() async {
    try {
      await _channel.invokeMethod<void>('cancelAll');
    } on MissingPluginException {
      // Ignored in tests / non-Android platforms
    } on PlatformException {
      // Ignored
    }
  }

  Future<ReminderDiagnosticStatus> checkStatus() async {
    try {
      final map =
          await _channel.invokeMethod<Map<Object?, Object?>>('checkStatus');
      if (map == null) return const ReminderDiagnosticStatus();
      return ReminderDiagnosticStatus.fromMap(map);
    } on MissingPluginException {
      return const ReminderDiagnosticStatus(
        batteryOptimizationDisabled: true,
        scheduledCount: 70,
      );
    } on PlatformException {
      return const ReminderDiagnosticStatus();
    }
  }

  Future<void> openSettings(String which) async {
    try {
      await _channel.invokeMethod<void>('openSettings', {'which': which});
    } on MissingPluginException {
      // Ignored
    } on PlatformException {
      // Ignored
    }
  }

  Future<void> triggerTestAlarm({
    required AlarmEventType type,
    required FardPrayer prayer,
    String? sound,
    AdhanDisplayStyle? displayStyle,
    AdhanAudioMode? audioMode,
    int delaySeconds = 0,
  }) async {
    try {
      await _channel.invokeMethod<void>('triggerTestAlarm', {
        'type': type.wireName,
        'prayer': prayer.key,
        'prayerTitleAr': prayer.titleAr,
        'sound': sound ??
            (type == AlarmEventType.iqama ? 'iqama_chime' : 'adhan_full'),
        if (displayStyle != null) 'displayStyle': displayStyle.key,
        if (audioMode != null) 'audioMode': audioMode.key,
        'delaySeconds': delaySeconds,
      });
    } on MissingPluginException {
      // Ignored
    } on PlatformException {
      // Ignored
    }
  }

  Future<void> stopPlayback() async {
    try {
      await _channel.invokeMethod<void>('stopPlayback');
    } on MissingPluginException {
      // Ignored
    } on PlatformException {
      // Ignored
    }
  }

  Future<void> previewSound(String soundKey) async {
    try {
      await _channel.invokeMethod<void>('previewSound', {'sound': soundKey});
    } on MissingPluginException {
      // Ignored
    } on PlatformException {
      // Ignored
    }
  }

  Future<void> stopPreview() async {
    try {
      await _channel.invokeMethod<void>('stopPreview');
    } on MissingPluginException {
      // Ignored
    } on PlatformException {
      // Ignored
    }
  }

  Future<List<Map<String, dynamic>>> consumePrayedLogs() async {
    try {
      final raw = await _channel.invokeMethod<List<Object?>>('consumePrayedLogs');
      if (raw == null) return const [];
      return raw
          .whereType<Map<Object?, Object?>>()
          .map(
            (m) => m.map(
              (k, v) => MapEntry(k.toString(), v),
            ),
          )
          .toList();
    } on MissingPluginException {
      return const [];
    } on PlatformException {
      return const [];
    }
  }
}
