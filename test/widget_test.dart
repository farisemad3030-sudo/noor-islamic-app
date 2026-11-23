import 'dart:convert';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:noor/app.dart';
import 'package:noor/core/l10n/app_strings.dart';
import 'package:noor/core/storage/theme_provider.dart';
import 'package:noor/features/azkar/azkar_models.dart';
import 'package:noor/features/azkar/azkar_providers.dart';
import 'package:noor/features/azkar/azkar_repository.dart';
import 'package:noor/features/prayer/adhan_bridge.dart';
import 'package:noor/features/prayer/prayer_models.dart';
import 'package:noor/features/prayer/prayer_providers.dart';
import 'package:noor/features/quran/mushaf_font_service.dart';
import 'package:noor/features/quran/quran_providers.dart';
import 'package:noor/features/quran/quran_repository.dart';

class _TestAzkarRepository extends AzkarRepository {
  const _TestAzkarRepository();

  @override
  Future<AzkarDataset> loadDataset() async {
    final raw = File('assets/data/azkar.json').readAsStringSync();
    return AzkarDataset.fromJson(jsonDecode(raw) as Map<String, dynamic>);
  }
}

class _FakeAdhanBridge extends AdhanBridgeClient {
  const _FakeAdhanBridge();

  @override
  Future<int> schedule({
    required List<ScheduledAlarmItem> events,
    required PrayerSettings settings,
  }) async =>
      events.length;

  @override
  Future<ReminderDiagnosticStatus> checkStatus() async =>
      const ReminderDiagnosticStatus(
        batteryOptimizationDisabled: true,
        scheduledCount: 70,
      );

  @override
  Future<List<Map<String, dynamic>>> consumePrayedLogs() async => const [];
}

Future<void> _pumpNoorApp(
  WidgetTester tester, {
  Map<String, Object> initialPrefs = const {},
}) async {
  SharedPreferences.setMockInitialValues(initialPrefs);
  final prefs = await SharedPreferences.getInstance();
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
        adhanBridgeProvider.overrideWithValue(const _FakeAdhanBridge()),
        azkarRepositoryProvider.overrideWithValue(const _TestAzkarRepository()),
        quranRepositoryProvider.overrideWith((ref) {
          final repo = QuranRepository(
            overrideQuranDbPath: 'assets/data/quran.db',
            overrideMushafDbPath: 'assets/data/mushaf_layout.db',
          );
          ref.onDispose(repo.dispose);
          return repo;
        }),
        mushafFontServiceProvider.overrideWithValue(
          MushafFontService(enableDownloads: false),
        ),
        liveClockProvider.overrideWith(
          (ref) => Stream.value(DateTime(2026, 11, 20, 14, 0)),
        ),
      ],
      child: const NoorApp(),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('Noor renders in Arabic RTL with 4 bottom tabs and real prayer times',
      (tester) async {
    await _pumpNoorApp(tester);

    // Verify RTL directionality
    final directionality = tester.widget<Directionality>(
      find.byType(Directionality).last,
    );
    expect(directionality.textDirection, TextDirection.rtl);

    // Verify Home content, prayer names, & 4 navigation tabs
    expect(find.text(AppStrings.appName), findsOneWidget);
    expect(find.text(AppStrings.prayerFajr), findsOneWidget);
    expect(find.text(AppStrings.prayerMaghrib), findsOneWidget);
    expect(find.text(AppStrings.tabHome), findsOneWidget);
    expect(find.text(AppStrings.tabQuran), findsOneWidget);
    expect(find.text(AppStrings.tabAzkar), findsOneWidget);
    expect(find.text(AppStrings.tabMore), findsOneWidget);

    // Open Reminder Check screen from Home top bar
    await tester.tap(find.text(AppStrings.reminderCheckTitle));
    await tester.pumpAndSettle();
    expect(find.text('١. تحديد الموقع الجغرافي'), findsOneWidget);

    // Navigate back to Home, then across all 4 tabs
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();

    await tester.tap(find.text(AppStrings.tabQuran));
    await tester.pumpAndSettle();
    expect(find.text(AppStrings.quranTitle), findsOneWidget);

    await tester.tap(find.text(AppStrings.tabAzkar));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pumpAndSettle();
    expect(find.text(AppStrings.azkarTitle), findsOneWidget);
    expect(find.text('حصن المسلم — موثّق بالتخريج'), findsOneWidget);

    await tester.tap(find.text(AppStrings.tabMore));
    await tester.pumpAndSettle();
    expect(find.text(AppStrings.moreTitle), findsOneWidget);

    // Regression check: returning backwards from More -> Quran -> Home stays interactive
    await tester.tap(find.text(AppStrings.tabQuran));
    await tester.pumpAndSettle();
    expect(find.text(AppStrings.quranTitle), findsOneWidget);

    await tester.tap(find.text(AppStrings.tabHome));
    await tester.pumpAndSettle();
    expect(find.text(AppStrings.prayerFajr), findsOneWidget);

    // Verify Home is truly hit-testable (no frozen overlay blocking taps)
    await tester.tap(find.text(AppStrings.reminderCheckTitle));
    await tester.pumpAndSettle();
    expect(find.text('١. تحديد الموقع الجغرافي'), findsOneWidget);
  });

  testWidgets('Theme selection persists via SharedPreferences', (tester) async {
    await _pumpNoorApp(tester, initialPrefs: {'noor_theme_mode': 'light'});

    // Go to More tab and select Dark theme
    await tester.tap(find.text(AppStrings.tabMore));
    await tester.pumpAndSettle();

    await tester.tap(find.text(AppStrings.themeDark));
    await tester.pumpAndSettle();

    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('noor_theme_mode'), 'dark');
  });
}
