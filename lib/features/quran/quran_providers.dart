import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/platform/noor_actions_client.dart';
import '../../core/storage/theme_provider.dart';
import 'mushaf/mushaf_theme.dart';
import 'mushaf_font_service.dart';
import 'quran_models.dart';
import 'quran_repository.dart';

final quranRepositoryProvider = Provider<QuranRepository>((ref) {
  final repo = QuranRepository();
  ref.onDispose(repo.dispose);
  return repo;
});

final mushafFontServiceProvider = Provider<MushafFontService>((ref) {
  final svc = MushafFontService();
  ref.onDispose(svc.dispose);
  return svc;
});

final surahListProvider = FutureProvider<List<SurahInfo>>((ref) {
  return ref.watch(quranRepositoryProvider).getSurahs();
});

final juzListProvider = FutureProvider<List<JuzInfo>>((ref) {
  return ref.watch(quranRepositoryProvider).getJuzs();
});

final hizbListProvider = FutureProvider<List<HizbQuarterInfo>>((ref) {
  return ref.watch(quranRepositoryProvider).getHizbs();
});

final surahAyahsProvider =
    FutureProvider.autoDispose.family<List<AyahItem>, int>((ref, sura) {
  return ref.watch(quranRepositoryProvider).getSurahAyahs(sura);
});

final mushafPageDataProvider =
    FutureProvider.autoDispose.family<MushafPageData, int>((ref, page) {
  return ref.watch(quranRepositoryProvider).getMushafPage(page);
});

final mushafPageFontProvider =
    FutureProvider.autoDispose.family<MushafFontResult, int>((ref, page) {
  final svc = ref.watch(mushafFontServiceProvider);
  svc.prefetchNeighbors(page);
  return svc.ensurePageFontLoaded(page);
});

/// Synced last-read position across Mushaf (604-page) and Verse-list modes.
class LastReadNotifier extends Notifier<LastReadPosition> {
  static const _storageKey = 'noor_quran_last_read_v1';

  @override
  LastReadPosition build() {
    final prefs = ref.watch(sharedPreferencesProvider);
    final raw = prefs.getString(_storageKey);
    if (raw == null || raw.isEmpty) return LastReadPosition.initial;
    try {
      final decoded = jsonDecode(raw) as Map<String, dynamic>;
      return LastReadPosition.fromJson(decoded);
    } catch (_) {
      return LastReadPosition.initial;
    }
  }

  Future<void> savePosition({
    required int sura,
    required int aya,
    required int page,
    required QuranReadingMode mode,
    String? suraName,
  }) async {
    final next = LastReadPosition(
      sura: sura.clamp(1, 114),
      aya: aya.clamp(1, 286),
      page: page.clamp(1, 604),
      mode: mode,
      updatedAtMs: DateTime.now().millisecondsSinceEpoch,
      suraName: (suraName != null && suraName.isNotEmpty)
          ? suraName
          : (sura == state.sura ? state.suraName : ''),
    );
    state = next;
    final prefs = ref.read(sharedPreferencesProvider);
    await prefs.setString(_storageKey, jsonEncode(next.toJson()));
  }

  Future<void> setPreferredMode(QuranReadingMode mode) async {
    await savePosition(
      sura: state.sura,
      aya: state.aya,
      page: state.page,
      mode: mode,
      suraName: state.suraName,
    );
  }
}

final lastReadProvider =
    NotifierProvider<LastReadNotifier, LastReadPosition>(
  LastReadNotifier.new,
);

/// Offline saved Quran ayah/page bookmarks stored in SharedPreferences.
class QuranBookmarksNotifier extends Notifier<List<QuranBookmark>> {
  static const _storageKey = 'noor_quran_bookmarks_v1';

  @override
  List<QuranBookmark> build() {
    final prefs = ref.watch(sharedPreferencesProvider);
    final raw = prefs.getString(_storageKey);
    if (raw == null || raw.isEmpty) return const [];
    try {
      final list = jsonDecode(raw) as List<dynamic>;
      return list
          .map((e) => QuranBookmark.fromJson(e as Map<String, dynamic>))
          .toList(growable: false);
    } catch (_) {
      return const [];
    }
  }

  bool isBookmarked(int sura, int aya) {
    final id = '$sura:$aya';
    return state.any((b) => b.id == id);
  }

  Future<bool> toggleBookmark({
    required int sura,
    required int aya,
    required int page,
    required String suraName,
    required String excerpt,
  }) async {
    final id = '$sura:$aya';
    final exists = state.any((b) => b.id == id);
    final List<QuranBookmark> next;
    if (exists) {
      next = state.where((b) => b.id != id).toList(growable: false);
    } else {
      final item = QuranBookmark(
        id: id,
        sura: sura,
        aya: aya,
        page: page,
        suraName: suraName,
        excerpt: excerpt,
        createdAtMs: DateTime.now().millisecondsSinceEpoch,
      );
      next = [item, ...state];
    }
    state = next;
    final prefs = ref.read(sharedPreferencesProvider);
    await prefs.setString(
      _storageKey,
      jsonEncode(next.map((e) => e.toJson()).toList(growable: false)),
    );
    return !exists;
  }

  Future<void> removeBookmark(String id) async {
    final next = state.where((b) => b.id != id).toList(growable: false);
    state = next;
    final prefs = ref.read(sharedPreferencesProvider);
    await prefs.setString(
      _storageKey,
      jsonEncode(next.map((e) => e.toJson()).toList(growable: false)),
    );
  }
}

final quranBookmarksProvider =
    NotifierProvider<QuranBookmarksNotifier, List<QuranBookmark>>(
  QuranBookmarksNotifier.new,
);

/// Configurable verse font scale for Verse-list mode.
class QuranFontSizeNotifier extends Notifier<double> {
  static const _storageKey = 'noor_quran_font_size_v1';

  @override
  double build() {
    final prefs = ref.watch(sharedPreferencesProvider);
    return (prefs.getDouble(_storageKey) ?? 26.0).clamp(18.0, 42.0);
  }

  Future<void> setSize(double size) async {
    final clamped = size.clamp(18.0, 42.0);
    state = clamped;
    await ref.read(sharedPreferencesProvider).setDouble(_storageKey, clamped);
  }

  Future<void> step(double delta) => setSize(state + delta);
}

final quranFontSizeProvider = NotifierProvider<QuranFontSizeNotifier, double>(
  QuranFontSizeNotifier.new,
);

/// Configurable zoom scale (`1.0x..2.5x`) for 604-page Madinah Mushaf.
class MushafZoomNotifier extends Notifier<double> {
  static const _storageKey = 'noor_mushaf_zoom_scale_v1';

  @override
  double build() {
    final prefs = ref.watch(sharedPreferencesProvider);
    return (prefs.getDouble(_storageKey) ?? 1.0).clamp(1.0, 2.5);
  }

  Future<void> setScale(double scale) async {
    final clamped = ((scale * 100).round() / 100.0).clamp(1.0, 2.5);
    state = clamped;
    await ref.read(sharedPreferencesProvider).setDouble(_storageKey, clamped);
  }

  Future<void> step(double delta) => setScale(state + delta);
  Future<void> reset() => setScale(1.0);
}

final mushafZoomProvider = NotifierProvider<MushafZoomNotifier, double>(
  MushafZoomNotifier.new,
);

/// Explicit reader paper theme override inside Mushaf & Verse-list views.
/// `null` follows the active app theme; `true` forces night dark paper;
/// `false` forces light cream paper even when the system/app is in dark mode.
class MushafNightModeNotifier extends Notifier<bool?> {
  static const _storageKey = 'noor_mushaf_paper_mode_v2';

  @override
  bool? build() {
    final prefs = ref.watch(sharedPreferencesProvider);
    final saved = prefs.getString(_storageKey);
    return switch (saved) {
      'dark' => true,
      'light' => false,
      _ => null,
    };
  }

  Future<void> toggleFromEffective(bool currentlyDark) async {
    await setEnabled(!currentlyDark);
  }

  Future<void> setEnabled(bool enabled) async {
    state = enabled;
    await ref
        .read(sharedPreferencesProvider)
        .setString(_storageKey, enabled ? 'dark' : 'light');
    await ref.read(mushafPaperThemeProvider.notifier).setTheme(
          enabled ? MushafPaperTheme.nightEmerald : MushafPaperTheme.day,
        );
  }
}

final mushafNightModeProvider =
    NotifierProvider<MushafNightModeNotifier, bool?>(
  MushafNightModeNotifier.new,
);

/// Keep-screen-on preference while reading the Quran.
class KeepScreenOnNotifier extends Notifier<bool> {
  static const _storageKey = 'noor_quran_keep_screen_on_v1';

  @override
  bool build() {
    final prefs = ref.watch(sharedPreferencesProvider);
    return prefs.getBool(_storageKey) ?? true;
  }

  Future<void> toggle() async {
    final next = !state;
    state = next;
    await ref.read(sharedPreferencesProvider).setBool(_storageKey, next);
    await const NoorActionsClient().setKeepScreenOn(next);
  }
}

final keepScreenOnProvider = NotifierProvider<KeepScreenOnNotifier, bool>(
  KeepScreenOnNotifier.new,
);
