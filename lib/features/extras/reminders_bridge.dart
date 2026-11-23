import 'package:flutter/services.dart';

import 'extras_models.dart';

/// Platform channel bridge to native Android AlarmManager for Azkar & Salawat reminders.
class RemindersBridgeClient {
  const RemindersBridgeClient();

  static const _channel = MethodChannel('app/reminders');

  Future<int> schedule(List<ScheduledReminderEvent> events) async {
    try {
      final count = await _channel.invokeMethod<int>('schedule', {
        'events': events.map((e) => e.toMap()).toList(growable: false),
      });
      return count ?? 0;
    } on MissingPluginException {
      return 0;
    } on PlatformException {
      return 0;
    }
  }

  Future<void> cancelAll() async {
    try {
      await _channel.invokeMethod<bool>('cancelAll');
    } on MissingPluginException {
      // No-op in headless widget tests
    } on PlatformException {
      // Best-effort
    }
  }

  Future<bool> sendTest({
    required String title,
    required String body,
    String kind = 'salawat',
  }) async {
    try {
      final ok = await _channel.invokeMethod<bool>('sendTest', {
        'title': title,
        'body': body,
        'kind': kind,
      });
      return ok ?? false;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }

  Future<int> scheduledCount() async {
    try {
      final count = await _channel.invokeMethod<int>('scheduledCount');
      return count ?? 0;
    } on MissingPluginException {
      return 0;
    } on PlatformException {
      return 0;
    }
  }
}
