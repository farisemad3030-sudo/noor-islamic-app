import 'package:audio_service/audio_service.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'app.dart';
import 'core/storage/theme_provider.dart';
import 'features/audio/audio_download_service.dart';
import 'features/audio/audio_providers.dart';
import 'features/audio/noor_audio_handler.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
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
    debugPrint('AudioService.init failed: $e\n$st');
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
