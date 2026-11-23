import 'dart:convert';

import 'package:flutter/services.dart';

class HomeWidgetConfig {
  const HomeWidgetConfig({
    this.theme = 'dark',
    this.showPrayersStrip = true,
    this.zikrMode = 'auto',
  });

  final String theme; // 'dark' | 'light'
  final bool showPrayersStrip;
  final String zikrMode; // 'auto' | 'morning' | 'evening' | 'sleep' | 'after_prayer' | 'tasbeeh'

  HomeWidgetConfig copyWith({
    String? theme,
    bool? showPrayersStrip,
    String? zikrMode,
  }) {
    return HomeWidgetConfig(
      theme: theme ?? this.theme,
      showPrayersStrip: showPrayersStrip ?? this.showPrayersStrip,
      zikrMode: zikrMode ?? this.zikrMode,
    );
  }
}

/// Platform channel bridge to native Android Home Screen AppWidgets (`app/widgets`).
class WidgetBridgeClient {
  const WidgetBridgeClient();

  static const _channel = MethodChannel('app/widgets');

  Future<HomeWidgetConfig> getConfig() async {
    try {
      final raw =
          await _channel.invokeMethod<Map<Object?, Object?>>('getConfig');
      if (raw == null) return const HomeWidgetConfig();
      return HomeWidgetConfig(
        theme: raw['theme']?.toString() ?? 'dark',
        showPrayersStrip: raw['showPrayersStrip'] as bool? ?? true,
        zikrMode: raw['zikrMode']?.toString() ?? 'auto',
      );
    } on MissingPluginException {
      return const HomeWidgetConfig();
    } on PlatformException {
      return const HomeWidgetConfig();
    }
  }

  Future<void> saveConfig(HomeWidgetConfig cfg) async {
    try {
      await _channel.invokeMethod<bool>('saveConfig', {
        'theme': cfg.theme,
        'showPrayersStrip': cfg.showPrayersStrip,
        'zikrMode': cfg.zikrMode,
      });
    } on MissingPluginException {
      // No-op in headless widget tests
    } on PlatformException {
      // Best-effort
    }
  }

  Future<void> syncAzkarPools(Map<String, List<Map<String, dynamic>>> pools) async {
    try {
      await _channel.invokeMethod<bool>('syncAzkarPools', {
        'json': jsonEncode(pools),
      });
    } on MissingPluginException {
      // No-op in tests
    } on PlatformException {
      // Best-effort
    }
  }

  Future<bool> pinPrayerWidget() async {
    try {
      final ok = await _channel.invokeMethod<bool>('pinPrayerWidget');
      return ok ?? false;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }

  Future<bool> pinZikrWidget() async {
    try {
      final ok = await _channel.invokeMethod<bool>('pinZikrWidget');
      return ok ?? false;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }

  Future<String?> consumeLaunchRoute() async {
    try {
      return await _channel.invokeMethod<String>('consumeLaunchRoute');
    } on MissingPluginException {
      return null;
    } on PlatformException {
      return null;
    }
  }
}
