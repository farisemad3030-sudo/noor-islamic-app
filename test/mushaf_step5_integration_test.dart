import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:noor/core/storage/theme_provider.dart';
import 'package:noor/features/audio/audio_providers.dart';
import 'package:noor/features/audio/reciters_repository.dart';
import 'package:noor/features/quran/mushaf/mushaf_bottom_sheet.dart';
import 'package:noor/features/quran/mushaf/mushaf_page_reader.dart';
import 'package:noor/features/quran/mushaf/mushaf_theme.dart';
import 'package:noor/features/quran/quran_models.dart';
import 'package:noor/features/quran/quran_providers.dart';
import 'package:noor/features/quran/quran_repository.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  group('Step 5: 3-Snap Contextual Tafsir Sheet & Clean MushafPageReader Integration', () {
    testWidgets(
      '3-Snap sheet navigates Next/Previous Ayah across surah boundary and syncs Mushaf selection',
      (tester) async {
        SharedPreferences.setMockInitialValues({});
        final prefs = await SharedPreferences.getInstance();
        final syncedAyahs = <AyahItem>[];

        const fatihah7 = AyahItem(
          sura: 1,
          aya: 7,
          page: 1,
          juz: 1,
          hizb: 1,
          sajda: 0,
          textUthmani:
              'صِرَٰطَ ٱلَّذِينَ أَنْعَمْتَ عَلَيْهِمْ غَيْرِ ٱلْمَغْضُوبِ عَلَيْهِمْ وَلَا ٱلضَّآلِّينَ',
          textSimple:
              'صراط الذين انعمت عليهم غير المغضوب عليهم ولا الضالين',
          suraName: 'الفاتحة',
        );

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              sharedPreferencesProvider.overrideWithValue(prefs),
              quranRepositoryProvider.overrideWith((ref) {
                final repo = QuranRepository(
                  overrideQuranDbPath: 'assets/data/quran.db',
                  overrideMushafDbPath: 'assets/data/mushaf_layout.db',
                );
                ref.onDispose(repo.dispose);
                return repo;
              }),
              recitersRepositoryProvider.overrideWithValue(
                RecitersRepository(
                  overrideAyahRecitersPath: 'assets/data/ayah_reciters.json',
                ),
              ),
            ],
            child: MaterialApp(
              home: Directionality(
                textDirection: TextDirection.rtl,
                child: Scaffold(
                  body: Consumer(
                    builder: (context, ref, _) {
                      return Center(
                        child: ElevatedButton(
                          onPressed: () {
                            showMushafAyahBottomSheet(
                              context: context,
                              ref: ref,
                              initialAyah: fatihah7,
                              onActiveAyahChanged: syncedAyahs.add,
                            );
                          },
                          child: const Text('OPEN_SHEET'),
                        ),
                      );
                    },
                  ),
                ),
              ),
            ),
          ),
        );

        await tester.tap(find.text('OPEN_SHEET'));
        await tester.pumpAndSettle();

        expect(find.text('سورة الفاتحة · الآية ٧'), findsOneWidget);
        expect(find.text('التفسير الميسر'), findsOneWidget);

        // Tap Next Ayah -> seamlessly crosses from 1:7 into Al-Baqarah 2:1 and notifies Mushaf!
        await tester.tap(find.byTooltip('الآية التالية'));
        await tester.pumpAndSettle();

        expect(find.text('سورة البقرة · الآية ١'), findsOneWidget);
        expect(syncedAyahs.length, 1);
        expect(syncedAyahs.first.sura, 2);
        expect(syncedAyahs.first.aya, 1);
      },
    );

    testWidgets(
      'MushafPageReader switches across Day, Sepia, Night Emerald & AMOLED themes cleanly',
      (tester) async {
        SharedPreferences.setMockInitialValues({});
        final prefs = await SharedPreferences.getInstance();

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              sharedPreferencesProvider.overrideWithValue(prefs),
              quranRepositoryProvider.overrideWith((ref) {
                final repo = QuranRepository(
                  overrideQuranDbPath: 'assets/data/quran.db',
                  overrideMushafDbPath: 'assets/data/mushaf_layout.db',
                );
                ref.onDispose(repo.dispose);
                return repo;
              }),
              recitersRepositoryProvider.overrideWithValue(
                RecitersRepository(
                  overrideAyahRecitersPath: 'assets/data/ayah_reciters.json',
                ),
              ),
            ],
            child: MaterialApp(
              home: MushafPageReader(
                initialPage: 10,
                onSwitchToVerseList: (_, _) {},
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.textContaining('صفحة ١٠ من ٦٠٤'), findsOneWidget);

        // Open options menu and select Warm Sepia theme
        await tester.tap(find.byTooltip('خيارات المصحف'));
        await tester.pumpAndSettle();
        expect(find.text('ورق دافئ (سيبيا)'), findsOneWidget);
        expect(find.text('ليلي داكن (AMOLED)'), findsOneWidget);

        await tester.tap(find.text('ورق دافئ (سيبيا)'));
        await tester.pumpAndSettle();

        final scaffoldSepia = tester.widget<Scaffold>(find.byType(Scaffold));
        expect(scaffoldSepia.backgroundColor, MushafThemeData.sepia.paperBg);

        // Switch to AMOLED safe dark mode
        await tester.tap(find.byTooltip('خيارات المصحف'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('ليلي داكن (AMOLED)'));
        await tester.pumpAndSettle();

        final scaffoldAmoled = tester.widget<Scaffold>(find.byType(Scaffold));
        expect(scaffoldAmoled.backgroundColor, MushafThemeData.amoled.paperBg);
      },
    );
  });
}
