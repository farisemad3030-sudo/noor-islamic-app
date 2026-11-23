import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/platform/noor_actions_client.dart';
import '../../core/storage/theme_provider.dart';
import 'azkar_models.dart';
import 'azkar_repository.dart';

final azkarRepositoryProvider = Provider<AzkarRepository>((ref) {
  return const AzkarRepository();
});

final noorActionsProvider = Provider<NoorActionsClient>((ref) {
  return const NoorActionsClient();
});

final azkarDatasetProvider = FutureProvider<AzkarDataset>((ref) async {
  return ref.watch(azkarRepositoryProvider).loadDataset();
});

class AzkarDailyProgressState {
  const AzkarDailyProgressState({
    required this.dateKey,
    required this.remainingById,
  });

  final String dateKey;
  final Map<String, int> remainingById;

  int remainingFor(ZikrItem item) => remainingById[item.id] ?? item.count;

  bool isCompleted(ZikrItem item) => remainingFor(item) <= 0;

  int completedCountIn(List<ZikrItem> items) =>
      items.where(isCompleted).length;

  static String formatDayKey(DateTime dt) {
    final y = dt.year.toString().padLeft(4, '0');
    final m = dt.month.toString().padLeft(2, '0');
    final d = dt.day.toString().padLeft(2, '0');
    return '$y-$m-$d';
  }
}

class AzkarProgressNotifier extends Notifier<AzkarDailyProgressState> {
  static const _prefsDateKey = 'noor_azkar_progress_date_v1';
  static const _prefsMapKey = 'noor_azkar_progress_map_v1';

  @override
  AzkarDailyProgressState build() {
    final prefs = ref.watch(sharedPreferencesProvider);
    final todayKey = AzkarDailyProgressState.formatDayKey(DateTime.now());
    final savedDate = prefs.getString(_prefsDateKey);

    if (savedDate != todayKey) {
      return AzkarDailyProgressState(dateKey: todayKey, remainingById: const {});
    }

    final rawMap = prefs.getString(_prefsMapKey);
    if (rawMap == null || rawMap.isEmpty) {
      return AzkarDailyProgressState(dateKey: todayKey, remainingById: const {});
    }

    try {
      final decoded = jsonDecode(rawMap) as Map<String, dynamic>;
      final parsed = <String, int>{
        for (final entry in decoded.entries)
          entry.key: (entry.value as num).toInt(),
      };
      return AzkarDailyProgressState(dateKey: todayKey, remainingById: parsed);
    } catch (_) {
      return AzkarDailyProgressState(dateKey: todayKey, remainingById: const {});
    }
  }

  /// Ensures stale progress from previous days resets automatically on midnight rollover.
  void ensureDateUpToDate([DateTime? now]) {
    final todayKey = AzkarDailyProgressState.formatDayKey(now ?? DateTime.now());
    if (state.dateKey != todayKey) {
      state = AzkarDailyProgressState(dateKey: todayKey, remainingById: const {});
      _persist();
    }
  }

  /// Decrements remaining repeat count for [item]. Returns new remaining count.
  Future<int> tapZikr(ZikrItem item, {DateTime? now}) async {
    ensureDateUpToDate(now);
    final current = state.remainingFor(item);
    if (current <= 0) return 0;

    final nextVal = current - 1;
    final nextMap = Map<String, int>.from(state.remainingById);
    nextMap[item.id] = nextVal;
    state = AzkarDailyProgressState(
      dateKey: state.dateKey,
      remainingById: nextMap,
    );
    await _persist();
    return nextVal;
  }

  Future<void> resetZikr(ZikrItem item) async {
    final nextMap = Map<String, int>.from(state.remainingById)
      ..remove(item.id);
    state = AzkarDailyProgressState(
      dateKey: state.dateKey,
      remainingById: nextMap,
    );
    await _persist();
  }

  Future<void> resetCategory(AzkarCategory category) async {
    final nextMap = Map<String, int>.from(state.remainingById);
    for (final item in category.items) {
      nextMap.remove(item.id);
    }
    state = AzkarDailyProgressState(
      dateKey: state.dateKey,
      remainingById: nextMap,
    );
    await _persist();
  }

  Future<void> _persist() async {
    final prefs = ref.read(sharedPreferencesProvider);
    await prefs.setString(_prefsDateKey, state.dateKey);
    await prefs.setString(_prefsMapKey, jsonEncode(state.remainingById));
  }
}

final azkarProgressProvider =
    NotifierProvider<AzkarProgressNotifier, AzkarDailyProgressState>(
  AzkarProgressNotifier.new,
);

class AzkarFavoritesNotifier extends Notifier<Set<String>> {
  static const _prefsKey = 'noor_azkar_favorites_v1';

  @override
  Set<String> build() {
    final prefs = ref.watch(sharedPreferencesProvider);
    return (prefs.getStringList(_prefsKey) ?? const <String>[]).toSet();
  }

  Future<void> toggle(String itemId) async {
    final next = Set<String>.from(state);
    if (!next.remove(itemId)) {
      next.add(itemId);
    }
    state = next;
    await ref
        .read(sharedPreferencesProvider)
        .setStringList(_prefsKey, next.toList());
  }
}

final azkarFavoritesProvider =
    NotifierProvider<AzkarFavoritesNotifier, Set<String>>(
  AzkarFavoritesNotifier.new,
);

class AzkarFontSizeNotifier extends Notifier<double> {
  static const _prefsKey = 'noor_azkar_font_size_v1';

  @override
  double build() {
    final prefs = ref.watch(sharedPreferencesProvider);
    return (prefs.getDouble(_prefsKey) ?? 22.0).clamp(16.0, 34.0);
  }

  Future<void> increase() => _set((state + 2).clamp(16.0, 34.0));
  Future<void> decrease() => _set((state - 2).clamp(16.0, 34.0));

  Future<void> _set(double size) async {
    state = size;
    await ref.read(sharedPreferencesProvider).setDouble(_prefsKey, size);
  }
}

final azkarFontSizeProvider =
    NotifierProvider<AzkarFontSizeNotifier, double>(
  AzkarFontSizeNotifier.new,
);
