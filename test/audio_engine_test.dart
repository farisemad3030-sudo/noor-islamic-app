import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:noor/core/storage/theme_provider.dart';
import 'package:noor/features/audio/audio_download_service.dart';
import 'package:noor/features/audio/audio_models.dart';
import 'package:noor/features/audio/audio_providers.dart';
import 'package:noor/features/audio/noor_audio_handler.dart';
import 'package:noor/features/audio/reciters_repository.dart';
import 'package:noor/features/quran/quran_models.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  group('Phase 5 Audio URL builders, queue expansion & auto page-turn (§7.4.1 & §7.5)', () {
    test('EveryAyah URL builder formats SSSAAA.mp3 accurately', () {
      expect(buildEveryAyahFileName(1, 1), '001001.mp3');
      expect(buildEveryAyahFileName(2, 1), '002001.mp3');
      expect(buildEveryAyahFileName(2, 255), '002255.mp3');
      expect(buildEveryAyahFileName(114, 6), '114006.mp3');
      expect(
        buildEveryAyahUrl('Minshawy_Murattal_128kbps', 2, 1),
        'https://everyayah.com/data/Minshawy_Murattal_128kbps/002001.mp3',
      );
    });

    test('MP3Quran surah URL builder normalizes trailing slash and pads surah number', () {
      expect(
        buildMp3QuranSurahUrl('https://cdn.mp3quran.net/audio/r1/', 2),
        'https://cdn.mp3quran.net/audio/r1/002.mp3',
      );
      expect(
        buildMp3QuranSurahUrl('https://cdn.mp3quran.net/audio/r1', 114),
        'https://cdn.mp3quran.net/audio/r1/114.mp3',
      );
    });

    test('expandAyahQueue handles ayah×N, page filter, and custom range accurately', () {
      const sample = [
        AyahQueueItem(sura: 2, aya: 1, page: 2, suraName: 'البقرة'),
        AyahQueueItem(sura: 2, aya: 2, page: 2, suraName: 'البقرة'),
        AyahQueueItem(sura: 2, aya: 3, page: 2, suraName: 'البقرة'),
        AyahQueueItem(sura: 2, aya: 6, page: 3, suraName: 'البقرة'),
      ];

      // Ayah × 3
      final repeated = expandAyahQueue(
        sample,
        const AyahRepeatConfig(mode: AyahRepeatMode.ayahTimesN, repeatCount: 3),
      );
      expect(repeated.length, 12);
      expect(repeated.take(3).map((e) => e.aya).toList(), [1, 1, 1]);
      expect(repeated.skip(3).take(3).map((e) => e.aya).toList(), [2, 2, 2]);

      // Page mode
      final pageOnly = expandAyahQueue(
        sample,
        const AyahRepeatConfig(mode: AyahRepeatMode.page),
        targetPage: 2,
      );
      expect(pageOnly.map((e) => e.aya).toList(), [1, 2, 3]);

      // Custom range (even reversed start/end)
      final range = expandAyahQueue(
        sample,
        const AyahRepeatConfig(
          mode: AyahRepeatMode.customRange,
          rangeStartAya: 3,
          rangeEndAya: 2,
        ),
        targetSura: 2,
      );
      expect(range.map((e) => e.aya).toList(), [2, 3]);
    });

    test('resolveAutoTurnPage returns target page only when crossing page boundaries', () {
      expect(resolveAutoTurnPage(currentPage: 2, activeAyahPage: 2), isNull);
      expect(resolveAutoTurnPage(currentPage: 2, activeAyahPage: 3), 3);
      expect(resolveAutoTurnPage(currentPage: 604, activeAyahPage: 1), 1);
      expect(resolveAutoTurnPage(currentPage: 1, activeAyahPage: 0), isNull);
      expect(resolveAutoTurnPage(currentPage: 1, activeAyahPage: 605), isNull);
    });

    test('ayah_reciters.json is SHA-256 locked in MANIFEST.json and has 19 valid reciters', () async {
      final manifest = jsonDecode(
        File('assets/data/MANIFEST.json').readAsStringSync(),
      ) as Map<String, dynamic>;
      final files = manifest['files'] as Map<String, dynamic>;
      const rel = 'assets/data/ayah_reciters.json';
      expect(files.containsKey(rel), isTrue);

      final bytes = File(rel).readAsBytesSync();
      final meta = files[rel] as Map<String, dynamic>;
      expect(bytes.length, meta['bytes']);
      expect(sha256.convert(bytes).toString(), meta['sha256']);

      final repo = RecitersRepository(overrideAyahRecitersPath: rel);
      final reciters = await repo.getAyahReciters();
      expect(reciters.length, 19);
      final ids = reciters.map((r) => r.id).toSet();
      expect(ids.length, 19);
      expect(
        reciters.first.ayahUrl(2, 1),
        startsWith('https://everyayah.com/data/'),
      );
      repo.dispose();
    });
  });

  group('AudioHandler headless playback, preferences & offline storage paths', () {
    test('NoorAudioHandler manages read-along, full-surah, speed, repeat, and sleep timer', () async {
      final tempDir = Directory.systemTemp.createTempSync('noor_audio_test_');
      addTearDown(() => tempDir.deleteSync(recursive: true));

      final dl = AudioDownloadService(overrideRootDir: tempDir);
      final handler = NoorAudioHandler(
        downloadService: dl,
        headlessTestMode: true,
      );
      addTearDown(() async {
        await handler.disposeHandler();
        dl.dispose();
      });

      const reciter = AyahReciter(
        id: 'minshawy_murattal',
        nameAr: 'محمد صديق المنشاوي',
        styleAr: 'مرتل',
        folder: 'Minshawy_Murattal_128kbps',
        bitrateKbps: 128,
        approxMushafMb: 780,
      );

      final err1 = await handler.playAyahReadAlong(
        reciter: reciter,
        baseItems: const [
          AyahQueueItem(sura: 112, aya: 1, page: 604, suraName: 'الإخلاص'),
          AyahQueueItem(sura: 112, aya: 2, page: 604, suraName: 'الإخلاص'),
        ],
        startSura: 112,
        startAya: 2,
        repeatConfig: const AyahRepeatConfig(),
        downloadBeforePlay: false,
        wifiOnly: false,
      );
      expect(err1, isNull);
      expect(handler.snapshot.mode, AudioPlaybackMode.ayahReadAlong);
      expect(handler.snapshot.isPlaying, isTrue);
      expect(handler.snapshot.activeSura, 112);
      expect(handler.snapshot.activeAya, 2);
      expect(handler.snapshot.activePage, 604);

      const mp3Reciter = Mp3QuranReciter(
        id: 1,
        name: 'إبراهيم الأخضر',
        letter: 'إ',
        moshafs: [
          Mp3QuranMoshaf(
            id: 1,
            name: 'حفص عن عاصم - مرتل',
            server: 'https://cdn.mp3quran.net/audio/ibrahim-akhdar/r1/',
            surahTotal: 114,
            surahList: [1, 2, 112],
          ),
        ],
      );
      const surahs = [
        SurahInfo(
          idx: 1,
          ayas: 7,
          start: 0,
          name: 'الفاتحة',
          tname: 'Al-Faatiha',
          ename: 'The Opening',
          type: 'Meccan',
          revelOrder: 5,
          rukus: 1,
          startPage: 1,
        ),
        SurahInfo(
          idx: 2,
          ayas: 286,
          start: 7,
          name: 'البقرة',
          tname: 'Al-Baqara',
          ename: 'The Cow',
          type: 'Medinan',
          revelOrder: 87,
          rukus: 40,
          startPage: 2,
        ),
      ];

      final err2 = await handler.playFullSurah(
        reciter: mp3Reciter,
        moshaf: mp3Reciter.moshafs.first,
        allSurahs: surahs,
        initialSura: 2,
      );
      expect(err2, isNull);
      expect(handler.snapshot.mode, AudioPlaybackMode.fullSurah);
      expect(handler.snapshot.activeSura, 2);
      expect(handler.snapshot.activeSuraName, 'البقرة');

      await handler.setPlaybackSpeed(1.25);
      expect(handler.snapshot.speed, 1.25);

      await handler.setSurahRepeatMode(SurahRepeatMode.singleSurah);
      expect(handler.snapshot.surahRepeat, SurahRepeatMode.singleSurah);

      handler.setSleepTimer(const Duration(minutes: 30));
      expect(handler.snapshot.sleepRemaining, isNotNull);
      handler.setSleepTimer(null);
      expect(handler.snapshot.sleepRemaining, isNull);

      await handler.stop();
      expect(handler.snapshot.mode, AudioPlaybackMode.idle);
      expect(handler.snapshot.isPlaying, isFalse);
    });

    test('AudioDownloadService stores ayah & surah MP3s in expected layout and deletes cleanly', () async {
      final tempDir = Directory.systemTemp.createTempSync('noor_dl_test_');
      addTearDown(() => tempDir.deleteSync(recursive: true));
      final dl = AudioDownloadService(overrideRootDir: tempDir);
      addTearDown(dl.dispose);

      final af = await dl.ayahFile('Minshawy_Murattal_128kbps', 2, 1);
      expect(af.path.endsWith('ayah/Minshawy_Murattal_128kbps/002001.mp3'), isTrue);
      af.parent.createSync(recursive: true);
      af.writeAsBytesSync(List<int>.filled(2048, 1));
      expect(await dl.isAyahDownloaded('Minshawy_Murattal_128kbps', 2, 1), isTrue);

      final sf = await dl.surahFile(7, 2, 18);
      expect(sf.path.endsWith('surah/7_2/018.mp3'), isTrue);
      sf.parent.createSync(recursive: true);
      sf.writeAsBytesSync(List<int>.filled(4096, 2));
      expect(await dl.getDownloadedSurahs(7, 2), {18});

      await dl.deleteSurahFile(7, 2, 18);
      expect(await dl.getDownloadedSurahs(7, 2), isEmpty);

      await dl.deleteAyahReciter('Minshawy_Murattal_128kbps');
      expect(await dl.isAyahDownloaded('Minshawy_Murattal_128kbps', 2, 1), isFalse);
    });

    test('Audio preferences (selected reciter, download-before-play, wifi-only, favorites) persist', () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final container = ProviderContainer(
        overrides: [sharedPreferencesProvider.overrideWithValue(prefs)],
      );
      addTearDown(container.dispose);

      await container.read(selectedAyahReciterIdProvider.notifier).select('alafasy');
      await container.read(downloadBeforePlayProvider.notifier).setEnabled(true);
      await container.read(wifiOnlyDownloadProvider.notifier).setEnabled(true);
      await container.read(favoriteRecitersProvider.notifier).toggle(42);

      final relaunched = ProviderContainer(
        overrides: [sharedPreferencesProvider.overrideWithValue(prefs)],
      );
      addTearDown(relaunched.dispose);

      expect(relaunched.read(selectedAyahReciterIdProvider), 'alafasy');
      expect(relaunched.read(downloadBeforePlayProvider), isTrue);
      expect(relaunched.read(wifiOnlyDownloadProvider), isTrue);
      expect(relaunched.read(favoriteRecitersProvider), {42});
    });

    test('downloadFileWithResume recovers automatically from HTTP 416 stale .part file', () async {
      final tempDir = Directory.systemTemp.createTempSync('noor_416_test_');
      addTearDown(() => tempDir.deleteSync(recursive: true));

      final payload = List<int>.filled(2048, 7);
      var requests = 0;
      final mockClient = MockClient.streaming((request, _) async {
        requests++;
        if (request.headers['Range'] != null) {
          return http.StreamedResponse(const Stream.empty(), 416);
        }
        return http.StreamedResponse(
          Stream.value(payload),
          200,
          contentLength: payload.length,
        );
      });

      final dl = AudioDownloadService(
        httpClient: mockClient,
        overrideRootDir: tempDir,
      );
      addTearDown(dl.dispose);

      final dest = File('${tempDir.path}/surah/1_1/001.mp3');
      dest.parent.createSync(recursive: true);
      // Plant a stale oversized .part file to trigger HTTP 416
      File('${dest.path}.part').writeAsBytesSync(List<int>.filled(4096, 9));

      final ok = await dl.downloadFileWithResume(
        url: Uri.parse('https://example.com/001.mp3'),
        destination: dest,
      );
      expect(ok, isTrue);
      expect(requests, 2);
      expect(dest.existsSync(), isTrue);
      expect(dest.lengthSync(), 2048);
      expect(File('${dest.path}.part').existsSync(), isFalse);
    });
  });
}
