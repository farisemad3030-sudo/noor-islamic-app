import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/storage/theme_provider.dart';
import 'audio_download_service.dart';
import 'audio_models.dart';
import 'noor_audio_handler.dart';
import 'reciters_repository.dart';

/// Overridden at app startup (in `main.dart`) with the initialized AudioService handler.
final audioDownloadServiceProvider = Provider<AudioDownloadService>((ref) {
  final svc = AudioDownloadService();
  ref.onDispose(svc.dispose);
  return svc;
});

final recitersRepositoryProvider = Provider<RecitersRepository>((ref) {
  final repo = RecitersRepository();
  ref.onDispose(repo.dispose);
  return repo;
});

final noorAudioHandlerProvider = Provider<NoorAudioHandler>((ref) {
  final dl = ref.watch(audioDownloadServiceProvider);
  final handler = NoorAudioHandler(downloadService: dl, headlessTestMode: true);
  ref.onDispose(handler.disposeHandler);
  return handler;
});

final ayahRecitersProvider = FutureProvider<List<AyahReciter>>((ref) {
  return ref.watch(recitersRepositoryProvider).getAyahReciters();
});

final mp3QuranRecitersProvider =
    FutureProvider.autoDispose<List<Mp3QuranReciter>>((ref) {
  return ref.watch(recitersRepositoryProvider).getMp3QuranReciters();
});

final audioSnapshotProvider = StreamProvider<AudioPlayerSnapshot>((ref) async* {
  final handler = ref.watch(noorAudioHandlerProvider);
  yield handler.snapshot;
  yield* handler.snapshotStream;
});

final audioDownloadProgressProvider =
    StreamProvider<AudioDownloadState?>((ref) async* {
  final dl = ref.watch(audioDownloadServiceProvider);
  yield dl.currentState;
  yield* dl.progressStream;
});

/// Persisted selected reciter ID for §7.4.1 in-mushaf ayah read-along.
class SelectedAyahReciterNotifier extends Notifier<String> {
  static const _storageKey = 'noor_selected_ayah_reciter_v1';

  @override
  String build() {
    final prefs = ref.watch(sharedPreferencesProvider);
    return prefs.getString(_storageKey) ?? 'minshawy_murattal';
  }

  Future<void> select(String reciterId) async {
    state = reciterId;
    await ref.read(sharedPreferencesProvider).setString(_storageKey, reciterId);
  }
}

final selectedAyahReciterIdProvider =
    NotifierProvider<SelectedAyahReciterNotifier, String>(
  SelectedAyahReciterNotifier.new,
);

/// §7.4.1 "Download before playing" preference — when true, read-along downloads
/// missing ayah files before playing and never streams.
class DownloadBeforePlayNotifier extends Notifier<bool> {
  static const _storageKey = 'noor_audio_download_before_play_v1';

  @override
  bool build() {
    final prefs = ref.watch(sharedPreferencesProvider);
    return prefs.getBool(_storageKey) ?? false;
  }

  Future<void> setEnabled(bool enabled) async {
    state = enabled;
    await ref.read(sharedPreferencesProvider).setBool(_storageKey, enabled);
  }
}

final downloadBeforePlayProvider =
    NotifierProvider<DownloadBeforePlayNotifier, bool>(
  DownloadBeforePlayNotifier.new,
);

/// §7.5 Wi-Fi-only download preference.
class WifiOnlyDownloadNotifier extends Notifier<bool> {
  static const _storageKey = 'noor_audio_wifi_only_v1';

  @override
  bool build() {
    final prefs = ref.watch(sharedPreferencesProvider);
    return prefs.getBool(_storageKey) ?? false;
  }

  Future<void> setEnabled(bool enabled) async {
    state = enabled;
    await ref.read(sharedPreferencesProvider).setBool(_storageKey, enabled);
  }
}

final wifiOnlyDownloadProvider =
    NotifierProvider<WifiOnlyDownloadNotifier, bool>(
  WifiOnlyDownloadNotifier.new,
);

/// Current repeat configuration for §7.4.1 in-mushaf ayah read-along.
class AyahRepeatConfigNotifier extends Notifier<AyahRepeatConfig> {
  @override
  AyahRepeatConfig build() => const AyahRepeatConfig();

  void update(AyahRepeatConfig next) => state = next;
}

final ayahRepeatConfigProvider =
    NotifierProvider<AyahRepeatConfigNotifier, AyahRepeatConfig>(
  AyahRepeatConfigNotifier.new,
);

/// Favorite MP3Quran reciter IDs persisted in SharedPreferences.
class FavoriteRecitersNotifier extends Notifier<Set<int>> {
  static const _storageKey = 'noor_favorite_mp3quran_reciters_v1';

  @override
  Set<int> build() {
    final prefs = ref.watch(sharedPreferencesProvider);
    final raw = prefs.getString(_storageKey);
    if (raw == null || raw.isEmpty) return const {};
    try {
      final list = (jsonDecode(raw) as List<dynamic>).cast<num>();
      return list.map((e) => e.toInt()).toSet();
    } catch (_) {
      return const {};
    }
  }

  Future<void> toggle(int reciterId) async {
    final next = Set<int>.from(state);
    if (next.contains(reciterId)) {
      next.remove(reciterId);
    } else {
      next.add(reciterId);
    }
    state = next;
    await ref
        .read(sharedPreferencesProvider)
        .setString(_storageKey, jsonEncode(next.toList(growable: false)));
  }
}

final favoriteRecitersProvider =
    NotifierProvider<FavoriteRecitersNotifier, Set<int>>(
  FavoriteRecitersNotifier.new,
);
