import 'dart:ui';

import 'package:audio_service/audio_service.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'app.dart';
import 'core/storage/theme_provider.dart';
import 'features/audio/audio_download_service.dart';
import 'features/audio/audio_providers.dart';
import 'features/audio/noor_audio_handler.dart';

void _installStabilityGuards() {
  // Bound decoded bitmap memory for smooth 604-page Mushaf swiping on 4 GB phones.
  PaintingBinding.instance.imageCache.maximumSize = 36;
  PaintingBinding.instance.imageCache.maximumSizeBytes = 64 << 20; // 64 MB

  // Capture synchronous Flutter framework errors cleanly without leaking raw stack traces to users.
  FlutterError.onError = (FlutterErrorDetails details) {
    if (kDebugMode) {
      FlutterError.presentError(details);
    }
  };

  // Capture unhandled asynchronous platform/isolate errors to prevent abrupt crashes.
  PlatformDispatcher.instance.onError = (Object error, StackTrace stack) {
    if (kDebugMode) {
      debugPrint('Uncaught platform error: $error\n$stack');
    }
    return true;
  };

  // Graceful Arabic RTL fallback widget instead of Flutter's grey/red crash box in release mode.
  ErrorWidget.builder = (FlutterErrorDetails details) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Material(
        color: const Color(0xFF0E1714),
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(
                  Icons.info_outline_rounded,
                  size: 40,
                  color: Color(0xFFD4AF37),
                ),
                const SizedBox(height: 12),
                const Text(
                  'حدث خلل بسيط أثناء عرض هذه الشاشة',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  kDebugMode
                      ? details.exceptionAsString()
                      : 'يُرجى الرجوع للشاشة السابقة أو إعادة المحاولة.',
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    color: Color(0xFFB7CBC2),
                    fontSize: 12.5,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  };
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  _installStabilityGuards();

  final prefs = await SharedPreferences.getInstance();
  final downloadService = AudioDownloadService();

  NoorAudioHandler audioHandler;
  try {
    audioHandler = await AudioService.init<NoorAudioHandler>(
      builder: () => NoorAudioHandler(downloadService: downloadService),
      config: const AudioServiceConfig(
        androidNotificationChannelId: 'com.faris.noor.quran_audio',
        androidNotificationChannelName: 'مشغّل تلاوة القرآن الكريم',
        androidNotificationChannelDescription:
            'التحكم في تشغيل وإيقاف تلاوة القرآن من شريط الإشعارات وشاشة القفل',
        androidNotificationIcon: 'drawable/ic_noor_notif',
        androidNotificationOngoing: false,
        androidStopForegroundOnPause: true,
        androidShowNotificationBadge: true,
      ),
    );
  } catch (e, st) {
    if (kDebugMode) {
      debugPrint('AudioService.init failed: $e\n$st');
    }
    // Graceful fallback if audio service initialization is unavailable.
    audioHandler = NoorAudioHandler(downloadService: downloadService);
  }

  runApp(
    ProviderScope(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
        audioDownloadServiceProvider.overrideWithValue(downloadService),
        noorAudioHandlerProvider.overrideWithValue(audioHandler),
      ],
      child: const NoorApp(),
    ),
  );
}
