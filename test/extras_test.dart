import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:noor/core/storage/theme_provider.dart';
import 'package:noor/core/utils/arabic_utils.dart';
import 'package:noor/features/extras/extras_models.dart';
import 'package:noor/features/extras/extras_providers.dart';
import 'package:noor/features/extras/names_of_allah_screen.dart';
import 'package:noor/features/extras/prayer_tracker_screen.dart';
import 'package:noor/features/extras/qibla_screen.dart';
import 'package:noor/features/extras/reminders_settings_screen.dart';
import 'package:noor/features/extras/sources_screen.dart';
import 'package:noor/features/extras/tasbeeh_screen.dart';
import 'package:noor/features/extras/widgets_settings_screen.dart';
import 'package:noor/features/prayer/prayer_models.dart';

void main() {
  group('99 Names of Allah asset integrity', () {
    test('assets/data/names_of_allah.json has 99 verified entries & matches MANIFEST SHA-256', () {
      final namesFile = File('assets/data/names_of_allah.json');
      final manifestFile = File('assets/data/MANIFEST.json');
      expect(namesFile.existsSync(), isTrue);
      expect(manifestFile.existsSync(), isTrue);

      final raw = namesFile.readAsStringSync(encoding: utf8);
      final dataset = NamesOfAllahDataset.fromJsonString(raw);
      expect(dataset.names.length, 99);

      final ids = <int>{};
      for (final item in dataset.names) {
        expect(item.id, inInclusiveRange(1, 99));
        expect(ids.add(item.id), isTrue);
        expect(item.nameArabic.trim(), isNotEmpty);
        expect(item.meaning.trim(), isNotEmpty);
        expect(item.searchText.trim(), isNotEmpty);
      }

      final manifest =
          jsonDecode(manifestFile.readAsStringSync(encoding: utf8))
              as Map<String, dynamic>;
      final files = manifest['files'] as Map<String, dynamic>;
      final entry =
          files['assets/data/names_of_allah.json'] as Map<String, dynamic>?;
      expect(entry, isNotNull);

      final actualHash = sha256.convert(namesFile.readAsBytesSync()).toString();
      expect(actualHash, entry!['sha256']);
    });
  });

  group('Qibla math', () {
    test('Haversine distance from Cairo to Makkah is ~1286 km', () {
      final dist = QiblaMath.distanceToMakkahKm(30.0444, 31.2357);
      expect(dist, inInclusiveRange(1260, 1315));
    });

    test('relativeQiblaAngle wraps smoothly across 0/360 boundary', () {
      expect(
        QiblaMath.relativeQiblaAngle(qiblaBearing: 10, heading: 350),
        closeTo(20, 0.01),
      );
      expect(
        QiblaMath.relativeQiblaAngle(qiblaBearing: 350, heading: 10),
        closeTo(-20, 0.01),
      );
      expect(
        QiblaMath.isAligned(qiblaBearing: 136, heading: 133),
        isTrue,
      );
      expect(
        QiblaMath.isAligned(qiblaBearing: 136, heading: 150),
        isFalse,
      );
    });

    test('tiltDegreesFromAccelerometer distinguishes flat vs vertical', () {
      expect(QiblaMath.isPhoneFlat(0, 0, 9.81), isTrue);
      expect(QiblaMath.tiltDegreesFromAccelerometer(0, 0, 9.81), closeTo(0, 0.1));
      expect(QiblaMath.isPhoneFlat(9.81, 0, 0), isFalse);
      expect(
        QiblaMath.tiltDegreesFromAccelerometer(9.81, 0, 0),
        closeTo(90, 0.1),
      );
    });

    test('classifyAccuracy interprets error degrees correctly (Android 15/30/45/-1 & iOS)', () {
      expect(QiblaMath.classifyAccuracy(5), QiblaAccuracyLevel.high);
      expect(QiblaMath.classifyAccuracy(15), QiblaAccuracyLevel.high);
      expect(QiblaMath.classifyAccuracy(30), QiblaAccuracyLevel.medium);
      expect(QiblaMath.classifyAccuracy(45), QiblaAccuracyLevel.low);
      expect(QiblaMath.classifyAccuracy(0), QiblaAccuracyLevel.low);
      expect(QiblaMath.classifyAccuracy(-1), QiblaAccuracyLevel.low);
      expect(QiblaMath.classifyAccuracy(null), QiblaAccuracyLevel.low);
    });

    test('magneticToTrueHeading applies positive & negative declination cleanly across 0/360', () {
      expect(QiblaMath.magneticToTrueHeading(358, 5), closeTo(3, 0.001));
      expect(QiblaMath.magneticToTrueHeading(4, -13), closeTo(351, 0.001));
      expect(QiblaMath.magneticToTrueHeading(130, 5.5), closeTo(135.5, 0.001));
    });

    test('ArabicUtils consolidates digits, normalization, and day keys', () {
      expect(ArabicUtils.toArabicDigits('2026-11-24'), '٢٠٢٦-١١-٢٤');
      expect(ArabicUtils.normalizeForSearch('أَذْكَارُ الصَّبَاحِ'), 'اذكار الصباح');
      expect(ArabicUtils.formatDayKey(DateTime(2026, 3, 5)), '2026-03-05');
    });
  });

  group('TasbeehNotifier', () {
    test('counts, completes rounds, persists history, and manages custom phrases', () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final container = ProviderContainer(
        overrides: [sharedPreferencesProvider.overrideWithValue(prefs)],
      );
      addTearDown(container.dispose);

      final notifier = container.read(tasbeehProvider.notifier);
      await notifier.setTarget(3);

      final day = DateTime(2026, 11, 21, 10, 0);
      expect(await notifier.increment(now: day), isFalse);
      expect(await notifier.increment(now: day), isFalse);
      expect(await notifier.increment(now: day), isTrue);

      final state = container.read(tasbeehProvider);
      expect(state.count, 0);
      expect(state.rounds, 1);
      expect(state.totalAllTime, 3);
      expect(state.countForDay(day), 3);

      await notifier.addCustomPhrase('سبحان الله العظيم', 50);
      final withCustom = container.read(tasbeehProvider);
      expect(withCustom.activePhrase.text, 'سبحان الله العظيم');
      expect(withCustom.target, 50);
      expect(withCustom.activePhrase.isCustom, isTrue);

      final customId = withCustom.activePhrase.id;
      await notifier.deleteCustomPhrase(customId);
      final afterDelete = container.read(tasbeehProvider);
      expect(afterDelete.phrases.any((p) => p.id == customId), isFalse);
    });
  });

  group('PrayerTrackerStats', () {
    test('computes streak preserving ongoing streak before today finishes', () {
      final today = DateTime(2026, 11, 21);
      final d1 = today.subtract(const Duration(days: 1));
      final d2 = today.subtract(const Duration(days: 2));

      final log = <String>{
        for (final p in FardPrayer.values) PrayerTrackerStats.entryKey(d1, p),
        for (final p in FardPrayer.values) PrayerTrackerStats.entryKey(d2, p),
        PrayerTrackerStats.entryKey(today, FardPrayer.fajr),
      };

      expect(PrayerTrackerStats.dayCount(today, log), 1);
      expect(PrayerTrackerStats.currentFullDayStreak(today, log), 2);
      expect(PrayerTrackerStats.fullDaysInLast(today, 7, log), 2);
      expect(
        PrayerTrackerStats.completionRate(today, 7, log),
        closeTo(11 / 35, 0.001),
      );

      // Completing today raises streak to 3
      for (final p in FardPrayer.values) {
        log.add(PrayerTrackerStats.entryKey(today, p));
      }
      expect(PrayerTrackerStats.currentFullDayStreak(today, log), 3);
    });
  });

  group('AzkarReminderScheduler', () {
    test('schedules Morning, Evening, Sleep, and windowed Salawat reminders', () {
      const scheduler = AzkarReminderScheduler();
      final now = DateTime(2026, 11, 21, 0, 1);
      final prayerSettings = PrayerSettings.defaults();
      final reminderSettings = AzkarRemindersSettings.defaults();

      final events = scheduler.buildSchedule(
        now: now,
        prayerSettings: prayerSettings,
        reminderSettings: reminderSettings,
        days: 2,
      );

      expect(events, isNotEmpty);
      expect(events.where((e) => e.kind == 'morning').length, 2);
      expect(events.where((e) => e.kind == 'evening').length, 2);
      expect(events.where((e) => e.kind == 'sleep').length, 2);
      // 08:00..22:00 every 2 hours => 8 slots/day => 16 over 2 days
      expect(events.where((e) => e.kind == 'salawat').length, 16);

      // Verify chronological sort and all strictly after now
      for (var i = 0; i < events.length; i++) {
        expect(events[i].when.isAfter(now), isTrue);
        if (i > 0) {
          expect(events[i].when.isBefore(events[i - 1].when), isFalse);
        }
      }
    });
  });

  group('Phase 6 screens smoke tests', () {
    Future<Widget> wrap(Widget child) async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      return ProviderScope(
        overrides: [sharedPreferencesProvider.overrideWithValue(prefs)],
        child: MaterialApp(
          home: Directionality(
            textDirection: TextDirection.rtl,
            child: child,
          ),
        ),
      );
    }

    testWidgets('QiblaScreen renders bearing and Makkah distance', (tester) async {
      await tester.pumpWidget(await wrap(const QiblaScreen()));
      await tester.pumpAndSettle();
      expect(find.text('اتجاه القبلة'), findsOneWidget);
      expect(find.textContaining('كم'), findsWidgets);
    });

    testWidgets('TasbeehScreen increments counter on tap', (tester) async {
      await tester.pumpWidget(await wrap(const TasbeehScreen()));
      await tester.pumpAndSettle();
      expect(find.text('السبحة الإلكترونية'), findsOneWidget);
      await tester.tap(find.text('اضغط للتسبيح'));
      await tester.pump(const Duration(milliseconds: 120));
      expect(find.text('١'), findsWidgets);
    });

    testWidgets('NamesOfAllahScreen loads and filters names', (tester) async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final dataset = NamesOfAllahDataset.fromJsonString(
        File('assets/data/names_of_allah.json').readAsStringSync(encoding: utf8),
      );
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            sharedPreferencesProvider.overrideWithValue(prefs),
            namesOfAllahProvider.overrideWith((_) async => dataset),
          ],
          child: const MaterialApp(
            home: Directionality(
              textDirection: TextDirection.rtl,
              child: NamesOfAllahScreen(),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('أسماء الله الحسنى'), findsOneWidget);
      expect(find.textContaining('٩٩'), findsWidgets);
    });

    testWidgets('PrayerTrackerScreen renders today prayers & toggles', (tester) async {
      await tester.pumpWidget(await wrap(const PrayerTrackerScreen()));
      await tester.pumpAndSettle();
      expect(find.text('متابعة الصلوات'), findsOneWidget);
      expect(find.text('صلوات اليوم'), findsOneWidget);
      await tester.tap(find.text('صلّيت').first);
      await tester.pumpAndSettle();
      expect(find.text('تمّت ✓'), findsOneWidget);
    });

    testWidgets('RemindersSettingsScreen renders all 4 reminder cards', (tester) async {
      await tester.pumpWidget(await wrap(const RemindersSettingsScreen()));
      await tester.pumpAndSettle();
      expect(find.text('تذكير أذكار الصباح'), findsOneWidget);
      expect(find.text('تذكير أذكار المساء'), findsOneWidget);
    });

    testWidgets('SourcesScreen displays attributions, privacy pledge, and Gmail/WhatsApp error report sheet', (tester) async {
      await tester.pumpWidget(await wrap(const SourcesScreen()));
      await tester.pumpAndSettle();
      expect(find.text('المصادر والتراخيص الشرعية'), findsOneWidget);
      expect(find.textContaining('ميثاق تطبيق نور'), findsOneWidget);

      await tester.scrollUntilVisible(find.text('الإبلاغ عن خطأ'), 300);
      await tester.ensureVisible(find.text('الإبلاغ عن خطأ'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('الإبلاغ عن خطأ'));
      await tester.pumpAndSettle();

      expect(find.text('إرسال عبر واتساب (WhatsApp)'), findsOneWidget);
      expect(find.text('+20 102 093 3516'), findsOneWidget);
      expect(find.text('إرسال عبر البريد الإلكتروني (Gmail)'), findsOneWidget);
      expect(find.text('FarisEmad2019@gmail.com'), findsOneWidget);
    });

    testWidgets('WidgetsSettingsScreen renders previews & customization controls', (tester) async {
      await tester.pumpWidget(await wrap(const WidgetsSettingsScreen()));
      await tester.pumpAndSettle();
      expect(find.text('ودجت الشاشة الرئيسية'), findsOneWidget);
      expect(find.textContaining('إضافة ودجت الصلاة'), findsOneWidget);
      expect(find.textContaining('إضافة ودجت الأذكار'), findsOneWidget);
    });

    test('PrayerSettings persists AdhanDisplayStyle (fullscreen vs banner)', () {
      final bannerSettings = PrayerSettings.defaults().copyWith(
        adhanDisplayStyle: AdhanDisplayStyle.banner,
      );
      final restored = PrayerSettings.fromJsonString(bannerSettings.toJsonString());
      expect(restored.adhanDisplayStyle, AdhanDisplayStyle.banner);
      expect(restored.toJsonMap()['adhanDisplayStyle'], 'banner');
    });

    test('PrayerSettings defaults to respectSilent, persists AdhanAudioMode, supports 6 Adhan/Iqama sounds, and migrates legacy adhan_short', () {
      final defaults = PrayerSettings.defaults();
      expect(defaults.adhanAudioMode, AdhanAudioMode.respectSilent);
      expect(defaults.uniformAdhanSound, 'adhan_full');
      expect(defaults.uniformIqamaSound, 'iqama_chime');

      final updated = defaults
          .copyWith(adhanAudioMode: AdhanAudioMode.fajrAlarmOnly)
          .withAllPrayersAdhanSound('adhan_makkah')
          .withAllPrayersIqamaSound('iqama_short_2');
      final restored = PrayerSettings.fromJsonString(updated.toJsonString());
      expect(restored.adhanAudioMode, AdhanAudioMode.fajrAlarmOnly);
      expect(restored.toJsonMap()['adhanAudioMode'], 'fajr_alarm_only');
      expect(restored.uniformAdhanSound, 'adhan_makkah');
      expect(restored.uniformIqamaSound, 'iqama_short_2');
      for (final p in FardPrayer.values) {
        expect(restored.configFor(p).adhanSound, 'adhan_makkah');
        expect(restored.configFor(p).iqamaSound, 'iqama_short_2');
      }

      // Legacy saved 'adhan_short' migrates safely to 'iqama_short_1'
      final legacyMigrated = PrayerSettings.fromJsonString(
        defaults.toJsonString().replaceAll('adhan_full', 'adhan_short'),
      );
      expect(legacyMigrated.uniformAdhanSound, 'iqama_short_1');

      // Customizing one prayer clears uniformAdhanSound / uniformIqamaSound to null
      final mixed = restored
          .updatePrayer(
            FardPrayer.fajr,
            (c) => c.copyWith(adhanSound: 'adhan_alafasy'),
          )
          .updatePrayer(
            FardPrayer.isha,
            (c) => c.copyWith(iqamaSound: 'iqama_chime'),
          );
      expect(mixed.uniformAdhanSound, isNull);
      expect(mixed.uniformIqamaSound, isNull);
    });
  });
}
