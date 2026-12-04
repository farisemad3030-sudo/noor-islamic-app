import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/storage/theme_provider.dart';
import '../prayer/prayer_models.dart';
import '../prayer/prayer_providers.dart';
import 'extras_models.dart';
import 'reminders_bridge.dart';

/// Offline 99 Names of Allah dataset (verified from Dr. Sa'id al-Qahtani).
/// Auto-disposes when the Names screen is closed to keep idle RAM low.
final namesOfAllahProvider =
    FutureProvider.autoDispose<NamesOfAllahDataset>((ref) async {
  final raw = await rootBundle.loadString('assets/data/names_of_allah.json');
  return NamesOfAllahDataset.fromJsonString(raw);
});

final remindersBridgeProvider = Provider<RemindersBridgeClient>((ref) {
  return const RemindersBridgeClient();
});

final azkarReminderSchedulerProvider = Provider<AzkarReminderScheduler>((ref) {
  return AzkarReminderScheduler(
    prayerService: ref.watch(prayerTimesServiceProvider),
  );
});

/// Persistent Tasbeeh counter state notifier.
class TasbeehNotifier extends Notifier<TasbeehState> {
  static const _prefsKey = 'noor_tasbeeh_state_v1';

  @override
  TasbeehState build() {
    final prefs = ref.watch(sharedPreferencesProvider);
    return TasbeehState.fromJsonString(prefs.getString(_prefsKey));
  }

  Future<void> _save(TasbeehState next) async {
    state = next;
    final prefs = ref.read(sharedPreferencesProvider);
    await prefs.setString(_prefsKey, next.toJsonString());
  }

  /// Increments the counter by 1, rolls over rounds when reaching [target],
  /// and records daily history. Returns true if a round just completed.
  Future<bool> increment({DateTime? now}) async {
    final dayKey = TasbeehState.dayKey(now ?? DateTime.now());
    final updatedDaily = Map<String, int>.from(state.dailyCounts);
    updatedDaily[dayKey] = (updatedDaily[dayKey] ?? 0) + 1;

    // Keep last 60 days of history to keep prefs compact
    if (updatedDaily.length > 60) {
      final sortedKeys = updatedDaily.keys.toList()..sort();
      while (sortedKeys.length > 60) {
        updatedDaily.remove(sortedKeys.removeAt(0));
      }
    }

    var nextCount = state.count + 1;
    var nextRounds = state.rounds;
    var completedRound = false;
    if (nextCount >= state.target) {
      nextCount = 0;
      nextRounds += 1;
      completedRound = true;
    }

    await _save(
      state.copyWith(
        count: nextCount,
        rounds: nextRounds,
        dailyCounts: updatedDaily,
        totalAllTime: state.totalAllTime + 1,
      ),
    );
    return completedRound;
  }

  Future<void> resetCurrent() async {
    await _save(state.copyWith(count: 0, rounds: 0));
  }

  Future<void> selectPhrase(String phraseId) async {
    final phrase = state.phrases.firstWhere(
      (p) => p.id == phraseId,
      orElse: () => state.phrases.first,
    );
    await _save(
      state.copyWith(
        selectedPhraseId: phrase.id,
        target: phrase.defaultTarget,
        count: 0,
        rounds: 0,
      ),
    );
  }

  Future<void> setTarget(int target) async {
    final clamped = target.clamp(1, 10000);
    await _save(
      state.copyWith(
        target: clamped,
        count: state.count >= clamped ? 0 : state.count,
      ),
    );
  }

  Future<void> toggleHaptic() async {
    await _save(state.copyWith(hapticEnabled: !state.hapticEnabled));
  }

  Future<void> toggleSound() async {
    await _save(state.copyWith(soundEnabled: !state.soundEnabled));
  }

  Future<void> addCustomPhrase(String text, int defaultTarget) async {
    final cleaned = text.trim();
    if (cleaned.isEmpty) return;
    final id = 'custom_${DateTime.now().millisecondsSinceEpoch}';
    final phrase = TasbeehPhrase(
      id: id,
      text: cleaned,
      defaultTarget: defaultTarget.clamp(1, 10000),
      isCustom: true,
    );
    await _save(
      state.copyWith(
        phrases: [...state.phrases, phrase],
        selectedPhraseId: id,
        target: phrase.defaultTarget,
        count: 0,
        rounds: 0,
      ),
    );
  }

  Future<void> deleteCustomPhrase(String phraseId) async {
    final remaining = state.phrases
        .where((p) => !(p.isCustom && p.id == phraseId))
        .toList(growable: false);
    if (remaining.length == state.phrases.length) return;
    final nextSelected = state.selectedPhraseId == phraseId
        ? remaining.first.id
        : state.selectedPhraseId;
    final selectedObj = remaining.firstWhere((p) => p.id == nextSelected);
    await _save(
      state.copyWith(
        phrases: remaining,
        selectedPhraseId: nextSelected,
        target: state.selectedPhraseId == phraseId
            ? selectedObj.defaultTarget
            : state.target,
        count: state.selectedPhraseId == phraseId ? 0 : state.count,
        rounds: state.selectedPhraseId == phraseId ? 0 : state.rounds,
      ),
    );
  }
}

final tasbeehProvider = NotifierProvider<TasbeehNotifier, TasbeehState>(
  TasbeehNotifier.new,
);

/// Persistent Azkar & Salawat reminder settings + native alarm synchronization.
class AzkarRemindersNotifier extends Notifier<AzkarRemindersSettings> {
  static const _prefsKey = 'noor_azkar_reminders_v1';

  @override
  AzkarRemindersSettings build() {
    final prefs = ref.watch(sharedPreferencesProvider);
    final prayerSettings = ref.watch(prayerSettingsProvider);
    final loaded =
        AzkarRemindersSettings.fromJsonString(prefs.getString(_prefsKey));
    Future.microtask(() => _syncNative(loaded, prayerSettings));
    return loaded;
  }

  Future<void> update(AzkarRemindersSettings next) async {
    state = next;
    final prefs = ref.read(sharedPreferencesProvider);
    await prefs.setString(_prefsKey, next.toJsonString());
    final prayerSettings = ref.read(prayerSettingsProvider);
    await _syncNative(next, prayerSettings);
  }

  Future<int> _syncNative(
    AzkarRemindersSettings settings,
    PrayerSettings prayerSettings,
  ) async {
    final scheduler = ref.read(azkarReminderSchedulerProvider);
    final bridge = ref.read(remindersBridgeProvider);
    final events = scheduler.buildSchedule(
      now: DateTime.now(),
      prayerSettings: prayerSettings,
      reminderSettings: settings,
    );
    if (events.isEmpty) {
      await bridge.cancelAll(settings: settings);
      return 0;
    }
    return bridge.schedule(events, settings: settings);
  }
}

final azkarRemindersProvider =
    NotifierProvider<AzkarRemindersNotifier, AzkarRemindersSettings>(
  AzkarRemindersNotifier.new,
);
