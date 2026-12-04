import 'dart:async';

import 'package:audio_service/audio_service.dart';
import 'package:audio_session/audio_session.dart';
import 'package:just_audio/just_audio.dart';

import '../quran/quran_models.dart';
import 'audio_download_service.dart';
import 'audio_models.dart';

/// Unified background audio handler powered by `just_audio` + `audio_service`.
/// Serves both §7.4.1 (in-mushaf ayah-by-ayah read-along) and §7.5 (full-surah
/// reciters library) with lock-screen and Bluetooth media controls.
class NoorAudioHandler extends BaseAudioHandler with QueueHandler, SeekHandler {
  NoorAudioHandler({
    required this.downloadService,
    this.headlessTestMode = false,
  }) {
    if (!headlessTestMode) {
      _player = AudioPlayer();
      unawaited(_initAudioSession());
      _bindPlayerStreams();
    }
  }

  final AudioDownloadService downloadService;
  final bool headlessTestMode;

  AudioPlayer? _player;
  final StreamController<AudioPlayerSnapshot> _snapshotController =
      StreamController<AudioPlayerSnapshot>.broadcast();
  AudioPlayerSnapshot _snapshot = const AudioPlayerSnapshot();

  List<AyahQueueItem> _activeAyahQueue = const [];
  List<int> _activeSurahNumbers = const [];
  Map<int, String> _surahNames = const {};
  Timer? _sleepTimer;
  Timer? _sleepTickTimer;

  Stream<AudioPlayerSnapshot> get snapshotStream => _snapshotController.stream;
  AudioPlayerSnapshot get snapshot => _snapshot;

  void _emit(AudioPlayerSnapshot next) {
    _snapshot = next;
    if (!_snapshotController.isClosed) {
      _snapshotController.add(next);
    }
  }

  Future<void> _initAudioSession() async {
    try {
      final session = await AudioSession.instance;
      await session.configure(const AudioSessionConfiguration.music());
    } catch (_) {
      // Best-effort in headless / unsupported environments.
    }
  }

  void _broadcastPlaybackState(
    AudioPlayer player, {
    ProcessingState? processingState,
    int? currentIndex,
  }) {
    final playing = player.playing;
    final state = processingState ?? player.processingState;
    final idx = currentIndex ?? player.currentIndex;

    playbackState.add(
      playbackState.value.copyWith(
        controls: [
          MediaControl.skipToPrevious,
          if (playing) MediaControl.pause else MediaControl.play,
          MediaControl.skipToNext,
          MediaControl.stop,
        ],
        systemActions: const {
          MediaAction.play,
          MediaAction.pause,
          MediaAction.playPause,
          MediaAction.stop,
          MediaAction.skipToNext,
          MediaAction.skipToPrevious,
          MediaAction.seek,
          MediaAction.seekForward,
          MediaAction.seekBackward,
        },
        androidCompactActionIndices: const [0, 1, 2],
        processingState: const {
          ProcessingState.idle: AudioProcessingState.idle,
          ProcessingState.loading: AudioProcessingState.loading,
          ProcessingState.buffering: AudioProcessingState.buffering,
          ProcessingState.ready: AudioProcessingState.ready,
          ProcessingState.completed: AudioProcessingState.completed,
        }[state]!,
        playing: playing,
        updatePosition: player.position,
        bufferedPosition: player.bufferedPosition,
        speed: player.speed,
        queueIndex: idx,
      ),
    );
  }

  void _bindPlayerStreams() {
    final player = _player;
    if (player == null) return;

    player.playbackEventStream.listen(
      (event) {
        final playing = player.playing;
        final buffering = event.processingState == ProcessingState.loading ||
            event.processingState == ProcessingState.buffering;

        _broadcastPlaybackState(
          player,
          processingState: event.processingState,
          currentIndex: event.currentIndex,
        );

        _emit(
          _snapshot.copyWith(
            isPlaying: playing,
            isBuffering: buffering,
            duration: player.duration ?? _snapshot.duration,
            speed: player.speed,
          ),
        );
      },
      onError: (Object err, StackTrace _) {
        _emit(
          _snapshot.copyWith(
            isPlaying: false,
            isBuffering: false,
            errorMessage: 'تعذّر تشغيل التلاوة. تحقق من الاتصال بالإنترنت.',
          ),
        );
      },
    );

    player.playerStateStream.listen((playerState) {
      _broadcastPlaybackState(
        player,
        processingState: playerState.processingState,
      );
    });

    player.positionStream.listen((pos) {
      if (_snapshot.isActive) {
        _emit(_snapshot.copyWith(position: pos));
      }
    });

    player.durationStream.listen((dur) {
      if (dur != null && _snapshot.isActive) {
        _emit(_snapshot.copyWith(duration: dur));
        final currentItem = mediaItem.value;
        if (currentItem != null && currentItem.duration != dur) {
          mediaItem.add(currentItem.copyWith(duration: dur));
        }
      }
    });

    player.currentIndexStream.listen((idx) {
      if (idx == null) return;
      _onQueueIndexChanged(idx);
    });

    player.processingStateStream.listen((state) {
      if (state == ProcessingState.completed) {
        _emit(_snapshot.copyWith(isPlaying: false, isBuffering: false));
      }
    });
  }

  void _onQueueIndexChanged(int idx) {
    if (_snapshot.mode == AudioPlaybackMode.ayahReadAlong &&
        idx >= 0 &&
        idx < _activeAyahQueue.length) {
      final item = _activeAyahQueue[idx];
      _emit(
        _snapshot.copyWith(
          activeSura: item.sura,
          activeAya: item.aya,
          activePage: item.page,
          activeSuraName: item.suraName,
        ),
      );
      mediaItem.add(
        MediaItem(
          id: 'ayah_${item.sura}_${item.aya}',
          title: 'سورة ${item.suraName} · آية ${toArabicDigits(item.aya)}',
          artist: _snapshot.activeReciterName,
          album: 'المصحف المرتل',
        ),
      );
    } else if (_snapshot.mode == AudioPlaybackMode.fullSurah &&
        idx >= 0 &&
        idx < _activeSurahNumbers.length) {
      final suraNum = _activeSurahNumbers[idx];
      final suraName = _surahNames[suraNum] ?? 'سورة $suraNum';
      _emit(
        _snapshot.copyWith(
          activeSura: suraNum,
          activeSuraName: suraName,
        ),
      );
      mediaItem.add(
        MediaItem(
          id: 'surah_${_snapshot.activeReciterId}_$suraNum',
          title: 'سورة $suraName',
          artist: _snapshot.activeReciterName,
          album: _snapshot.activeRiwayah,
        ),
      );
    }
  }

  /// §7.4.1 — Plays gapless ayah-by-ayah read-along inside Mushaf or Verse List.
  Future<String?> playAyahReadAlong({
    required AyahReciter reciter,
    required List<AyahQueueItem> baseItems,
    required int startSura,
    required int startAya,
    required AyahRepeatConfig repeatConfig,
    required bool downloadBeforePlay,
    required bool wifiOnly,
    int? targetPage,
  }) async {
    if (baseItems.isEmpty) return 'لا توجد آيات للتشغيل.';

    final expanded = expandAyahQueue(
      baseItems,
      repeatConfig,
      targetPage: targetPage,
      targetSura: startSura,
    );
    if (expanded.isEmpty) return 'لا توجد آيات في النطاق المحدد.';

    var startIndex = expanded.indexWhere(
      (e) => e.sura == startSura && e.aya == startAya,
    );
    if (startIndex < 0) startIndex = 0;

    final startItem = expanded[startIndex];
    _activeAyahQueue = expanded;
    _activeSurahNumbers = const [];

    _emit(
      _snapshot.copyWith(
        mode: AudioPlaybackMode.ayahReadAlong,
        isPlaying: false,
        isBuffering: true,
        activeSura: startItem.sura,
        activeAya: startItem.aya,
        activePage: startItem.page,
        activeSuraName: startItem.suraName,
        activeReciterName: reciter.displayName,
        activeRiwayah: 'تلاوة آية بآية',
        ayahRepeat: repeatConfig,
        clearError: true,
      ),
    );

    if (downloadBeforePlay) {
      // Download every unique missing ayah in the active queue BEFORE playing.
      final uniqueKeys = <(int, int)>[];
      final seen = <(int, int)>{};
      for (final item in expanded) {
        final key = (item.sura, item.aya);
        if (seen.add(key)) uniqueKeys.add(key);
      }

      final missing = <(int, int)>[];
      for (final (s, a) in uniqueKeys) {
        if (!await downloadService.isAyahDownloaded(reciter.folder, s, a)) {
          missing.add((s, a));
        }
      }

      if (missing.isNotEmpty) {
        _emit(
          _snapshot.copyWith(
            isPreparingDownload: true,
            prepareStatusText:
                'جاري تحميل ${toArabicDigits(missing.length)} آية قبل التشغيل...',
          ),
        );
        final err = await downloadService.downloadAyahBatch(
          reciter: reciter,
          ayahs: missing,
          label: 'تحميل تلاوة ${reciter.nameAr}',
          wifiOnly: wifiOnly,
          requiredFreeMb: 10,
        );
        _emit(
          _snapshot.copyWith(
            isPreparingDownload: false,
            clearPrepareStatus: true,
          ),
        );
        if (err != null) {
          _emit(_snapshot.copyWith(isBuffering: false, errorMessage: err));
          return err;
        }
      }
    }

    if (headlessTestMode || _player == null) {
      _emit(_snapshot.copyWith(isPlaying: true, isBuffering: false));
      return null;
    }

    try {
      final sources = <AudioSource>[];
      for (final item in expanded) {
        final localFile = await downloadService.ayahFile(
          reciter.folder,
          item.sura,
          item.aya,
        );
        if (localFile.existsSync() && localFile.lengthSync() > 512) {
          sources.add(AudioSource.file(localFile.path));
        } else {
          sources.add(
            AudioSource.uri(Uri.parse(reciter.ayahUrl(item.sura, item.aya))),
          );
        }
      }

      final loopAll = repeatConfig.mode == AyahRepeatMode.page ||
          repeatConfig.mode == AyahRepeatMode.surah ||
          repeatConfig.mode == AyahRepeatMode.customRange;

      await _player!.stop();
      await _player!.setLoopMode(loopAll ? LoopMode.all : LoopMode.off);
      _onQueueIndexChanged(startIndex);
      await _player!.setAudioSources(
        sources,
        initialIndex: startIndex,
        initialPosition: Duration.zero,
        preload: false,
      );
      _onQueueIndexChanged(startIndex);
      unawaited(_player!.play());
      _broadcastPlaybackState(_player!);
      return null;
    } on PlayerInterruptedException {
      return null;
    } catch (_) {
      const msg = 'تعذّر بدء التلاوة. تحقق من الاتصال بالإنترنت.';
      _emit(
        _snapshot.copyWith(
          isPlaying: false,
          isBuffering: false,
          errorMessage: msg,
        ),
      );
      return msg;
    }
  }

  /// §7.5 — Plays a full surah from an MP3Quran.net reciter (offline file first).
  /// When [autoDownloadIfMissing] is true and the surah isn't cached yet, it
  /// streams immediately AND downloads the MP3 in parallel so it saves offline.
  Future<String?> playFullSurah({
    required Mp3QuranReciter reciter,
    required Mp3QuranMoshaf moshaf,
    required List<SurahInfo> allSurahs,
    required int initialSura,
    SurahRepeatMode? repeatMode,
    bool autoDownloadIfMissing = true,
    bool wifiOnly = false,
  }) async {
    if (moshaf.surahList.isEmpty) return 'لا توجد سور متاحة لهذا القارئ.';

    final nameMap = {for (final s in allSurahs) s.idx: s.name};
    _surahNames = nameMap;
    _activeSurahNumbers = moshaf.surahList;
    _activeAyahQueue = const [];

    var startIndex = _activeSurahNumbers.indexOf(initialSura);
    if (startIndex < 0) startIndex = 0;
    final actualSura = _activeSurahNumbers[startIndex];
    final actualSuraName = nameMap[actualSura] ?? 'سورة $actualSura';
    final effectiveRepeat = repeatMode ?? _snapshot.surahRepeat;

    _emit(
      _snapshot.copyWith(
        mode: AudioPlaybackMode.fullSurah,
        isPlaying: false,
        isBuffering: true,
        position: Duration.zero,
        duration: Duration.zero,
        activeSura: actualSura,
        activeSuraName: actualSuraName,
        activeReciterName: reciter.name,
        activeRiwayah: moshaf.name,
        activeReciterId: reciter.id,
        activeMoshafId: moshaf.id,
        surahRepeat: effectiveRepeat,
        clearError: true,
      ),
    );

    if (headlessTestMode || _player == null) {
      _emit(_snapshot.copyWith(isPlaying: true, isBuffering: false));
      return null;
    }

    try {
      final sources = <AudioSource>[];
      var isInitialDownloaded = false;
      for (final suraNum in _activeSurahNumbers) {
        final localFile = await downloadService.surahFile(
          reciter.id,
          moshaf.id,
          suraNum,
        );
        if (localFile.existsSync() && localFile.lengthSync() > 1024) {
          if (suraNum == actualSura) isInitialDownloaded = true;
          sources.add(AudioSource.file(localFile.path));
        } else {
          sources.add(
            AudioSource.uri(Uri.parse(moshaf.surahUrl(suraNum))),
          );
        }
      }

      // Download and play simultaneously when not yet saved offline.
      if (autoDownloadIfMissing &&
          !isInitialDownloaded &&
          downloadService.currentState?.isRunning != true) {
        unawaited(
          downloadService.downloadFullSurahs(
            reciter: reciter,
            moshaf: moshaf,
            surahs: [actualSura],
            label: 'سورة $actualSuraName',
            wifiOnly: wifiOnly,
          ),
        );
      }

      await _player!.stop();
      await _applySurahLoopMode(effectiveRepeat);
      _onQueueIndexChanged(startIndex);
      await _player!.setAudioSources(
        sources,
        initialIndex: startIndex,
        initialPosition: Duration.zero,
        preload: false,
      );
      _onQueueIndexChanged(startIndex);
      unawaited(_player!.play());
      _broadcastPlaybackState(_player!);
      return null;
    } on PlayerInterruptedException {
      return null;
    } catch (_) {
      const msg = 'تعذّر تشغيل السورة. تحقق من الاتصال بالإنترنت.';
      _emit(
        _snapshot.copyWith(
          isPlaying: false,
          isBuffering: false,
          errorMessage: msg,
        ),
      );
      return msg;
    }
  }

  Future<void> _applySurahLoopMode(SurahRepeatMode mode) async {
    final loop = switch (mode) {
      SurahRepeatMode.off => LoopMode.off,
      SurahRepeatMode.singleSurah => LoopMode.one,
      SurahRepeatMode.playlist => LoopMode.all,
    };
    await _player?.setLoopMode(loop);
  }

  Future<void> setSurahRepeatMode(SurahRepeatMode mode) async {
    _emit(_snapshot.copyWith(surahRepeat: mode));
    if (_snapshot.mode == AudioPlaybackMode.fullSurah) {
      await _applySurahLoopMode(mode);
    }
  }

  Future<void> setPlaybackSpeed(double speed) async {
    final clamped = speed.clamp(0.75, 1.5);
    _emit(_snapshot.copyWith(speed: clamped));
    await _player?.setSpeed(clamped);
  }

  /// Sets (or clears when `null`) an automatic playback sleep timer.
  void setSleepTimer(Duration? duration) {
    _sleepTimer?.cancel();
    _sleepTickTimer?.cancel();
    if (duration == null || duration <= Duration.zero) {
      _emit(_snapshot.copyWith(clearSleepTimer: true));
      return;
    }
    final endsAt = DateTime.now().add(duration);
    _emit(_snapshot.copyWith(sleepTimerEndsAt: endsAt));
    _sleepTimer = Timer(duration, () {
      _sleepTickTimer?.cancel();
      unawaited(pause());
      _emit(_snapshot.copyWith(clearSleepTimer: true));
    });
    _sleepTickTimer = Timer.periodic(const Duration(seconds: 15), (_) {
      if (_snapshot.sleepTimerEndsAt != null) {
        _emit(_snapshot.copyWith());
      }
    });
  }

  @override
  Future<void> play() async {
    if (headlessTestMode) {
      _emit(_snapshot.copyWith(isPlaying: true));
      return;
    }
    await _player?.play();
  }

  @override
  Future<void> pause() async {
    if (headlessTestMode) {
      _emit(_snapshot.copyWith(isPlaying: false));
      return;
    }
    await _player?.pause();
  }

  @override
  Future<void> stop() async {
    _sleepTimer?.cancel();
    _sleepTickTimer?.cancel();
    if (!headlessTestMode) {
      await _player?.stop();
    }
    _emit(const AudioPlayerSnapshot());
    await super.stop();
  }

  @override
  Future<void> seek(Duration position) async {
    if (headlessTestMode) {
      _emit(_snapshot.copyWith(position: position));
      return;
    }
    await _player?.seek(position);
  }

  @override
  Future<void> skipToNext() async {
    if (headlessTestMode) return;
    if (_player?.hasNext ?? false) {
      await _player?.seekToNext();
    }
  }

  @override
  Future<void> skipToPrevious() async {
    if (headlessTestMode) return;
    if (_player?.hasPrevious ?? false) {
      await _player?.seekToPrevious();
    }
  }

  Future<void> disposeHandler() async {
    _sleepTimer?.cancel();
    _sleepTickTimer?.cancel();
    await _player?.dispose();
    await _snapshotController.close();
  }
}
