import 'dart:convert';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:noor/app.dart';
import 'package:noor/core/l10n/app_strings.dart';
import 'package:noor/core/storage/theme_provider.dart';
import 'package:noor/features/audio/audio_providers.dart';
import 'package:noor/features/audio/reciters_repository.dart';
import 'package:noor/features/azkar/azkar_models.dart';
import 'package:noor/features/azkar/azkar_providers.dart';
import 'package:noor/features/azkar/azkar_repository.dart';
import 'package:noor/features/prayer/adhan_bridge.dart';
import 'package:noor/features/prayer/prayer_models.dart';
import 'package:noor/features/prayer/prayer_providers.dart';
import 'package:noor/features/quran/mushaf_font_service.dart';
import 'package:noor/features/quran/quran_providers.dart';
import 'package:noor/features/quran/quran_repository.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _TestAzkarRepo extends AzkarRepository {
  const _TestAzkarRepo();
  @override
  Future<AzkarDataset> loadDataset() async => AzkarDataset.fromJson(
        jsonDecode(File('assets/data/azkar.json').readAsStringSync())
            as Map<String, dynamic>,
      );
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

Future<void> _pumpApp(WidgetTester tester) async {
  SharedPreferences.setMockInitialValues({});
  final prefs = await SharedPreferences.getInstance();
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
        adhanBridgeProvider.overrideWithValue(const _FakeAdhanBridge()),
        azkarRepositoryProvider.overrideWithValue(const _TestAzkarRepo()),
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
        recitersRepositoryProvider.overrideWithValue(
          RecitersRepository(
            overrideAyahRecitersPath: 'assets/data/ayah_reciters.json',
          ),
        ),
        liveClockProvider.overrideWith(
          (ref) => Stream.value(DateTime(2026, 11, 21, 13, 0)),
        ),
      ],
      child: const NoorApp(),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets(
    'Quran tab lists Surahs/Juz/Hizb, opens 604-page Mushaf, opens Tafsir sheet directly, and saves bookmark',
    (tester) async {
      await _pumpApp(tester);

      await tester.tap(find.text(AppStrings.tabQuran));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));
      await tester.pumpAndSettle();

      // Index shows Surahs & Juz tabs (and no Verse-list toggle)
      expect(find.text('سورة الفاتحة'), findsOneWidget);
      expect(find.text('سورة البقرة'), findsOneWidget);
      expect(find.text('الأجزاء (٣٠)'), findsOneWidget);
      expect(find.text('قائمة الآيات والتفسير'), findsNothing);

      // Open Al-Fatihah from Surah index directly in Mushaf mode
      await tester.tap(find.text('سورة الفاتحة'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pumpAndSettle();

      expect(find.text('صفحة ١ من ٦٠٤ · الجزء ١'), findsOneWidget);
      expect(find.byTooltip('عرض الآيات'), findsNothing);

      // Verify 1-finger horizontal swipe in RTL Mushaf flips smoothly to Page 2
      await tester.fling(find.byType(PageView), const Offset(500, 0), 1200);
      await tester.pumpAndSettle();
      expect(find.text('صفحة ٢ من ٦٠٤ · الجزء ١'), findsOneWidget);

      // Swipe back to Page 1 and tap directly on Al-Fatihah text inside the
      // Mushaf canvas to open Al-Tafsir al-Muyassar bottom sheet directly.
      await tester.fling(find.byType(PageView), const Offset(-500, 0), 1200);
      await tester.pumpAndSettle();
      expect(find.text('صفحة ١ من ٦٠٤ · الجزء ١'), findsOneWidget);

      await tester.tap(find.byType(PageView));
      await tester.pumpAndSettle();
      expect(find.text('التفسير الميسر'), findsOneWidget);
      expect(find.text('علامة مرجعية'), findsOneWidget);

      // Save bookmark from sheet
      await tester.tap(find.text('علامة مرجعية'));
      await tester.pumpAndSettle();
      expect(find.text('محفوظة'), findsOneWidget);
    },
  );
}
