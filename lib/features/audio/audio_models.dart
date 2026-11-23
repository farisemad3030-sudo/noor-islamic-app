import '../quran/quran_models.dart';

/// Builds canonical EveryAyah file name: `(2, 1) -> '002001.mp3'`.
String buildEveryAyahFileName(int sura, int aya) {
  final s = sura.clamp(1, 114).toString().padLeft(3, '0');
  final a = aya.clamp(1, 286).toString().padLeft(3, '0');
  return '$s$a.mp3';
}

/// Builds canonical EveryAyah HTTPS URL:
/// `(folder, 2, 1) -> 'https://everyayah.com/data/<folder>/002001.mp3'`.
String buildEveryAyahUrl(String folder, int sura, int aya) {
  final cleanFolder = folder.replaceAll(RegExp(r'^/+|/+$'), '');
  return 'https://everyayah.com/data/$cleanFolder/${buildEveryAyahFileName(sura, aya)}';
}

/// Builds canonical MP3Quran.net surah URL:
/// `(server, 2) -> '<server>/002.mp3'`.
String buildMp3QuranSurahUrl(String server, int sura) {
  final base = server.endsWith('/') ? server : '$server/';
  final s = sura.clamp(1, 114).toString().padLeft(3, '0');
  return '$base$s.mp3';
}

/// Returns the target Mushaf page to auto-turn to when the actively recited
/// ayah moves onto a different page; returns `null` if no page flip is needed.
int? resolveAutoTurnPage({
  required int currentPage,
  required int activeAyahPage,
}) {
  if (activeAyahPage < 1 || activeAyahPage > 604) return null;
  if (activeAyahPage == currentPage) return null;
  return activeAyahPage;
}

class AyahReciter {
  const AyahReciter({
    required this.id,
    required this.nameAr,
    required this.styleAr,
    required this.folder,
    required this.bitrateKbps,
    required this.approxMushafMb,
  });

  final String id;
  final String nameAr;
  final String styleAr;
  final String folder;
  final int bitrateKbps;
  final int approxMushafMb;

  String get displayName => '$nameAr ($styleAr)';

  String ayahUrl(int sura, int aya) => buildEveryAyahUrl(folder, sura, aya);

  /// Rough MB estimate for a surah based on ayah count out of 6,236 total ayahs.
  double estimateSurahMb(int ayahCount) {
    final ratio = ayahCount.clamp(1, 286) / 6236.0;
    return (approxMushafMb * ratio).clamp(0.4, approxMushafMb.toDouble());
  }

  factory AyahReciter.fromJson(Map<String, dynamic> json) {
    return AyahReciter(
      id: json['id'] as String,
      nameAr: json['nameAr'] as String,
      styleAr: json['styleAr'] as String? ?? 'مرتل',
      folder: json['folder'] as String,
      bitrateKbps: (json['bitrateKbps'] as num?)?.toInt() ?? 128,
      approxMushafMb: (json['approxMushafMb'] as num?)?.toInt() ?? 800,
    );
  }
}

class Mp3QuranMoshaf {
  const Mp3QuranMoshaf({
    required this.id,
    required this.name,
    required this.server,
    required this.surahTotal,
    required this.surahList,
  });

  final int id;
  final String name;
  final String server;
  final int surahTotal;
  final List<int> surahList;

  String surahUrl(int sura) => buildMp3QuranSurahUrl(server, sura);

  String get riwayahBucket {
    if (name.contains('حفص')) return 'حفص';
    if (name.contains('ورش')) return 'ورش';
    if (name.contains('قالون')) return 'قالون';
    if (name.contains('الدوري')) return 'الدوري';
    return 'روايات أخرى';
  }

  /// Rough size estimate (~650 MB for a full 114-surah 128kbps mushaf).
  int get approxMushafMb => (surahTotal * 5.7).round().clamp(5, 900);

  factory Mp3QuranMoshaf.fromJson(Map<String, dynamic> json) {
    final rawList = (json['surah_list'] as String? ?? '').trim();
    final parsedSurahs = rawList.isEmpty
        ? <int>[]
        : rawList
            .split(',')
            .map((e) => int.tryParse(e.trim()))
            .whereType<int>()
            .where((n) => n >= 1 && n <= 114)
            .toList(growable: false);
    return Mp3QuranMoshaf(
      id: (json['id'] as num).toInt(),
      name: (json['name'] as String? ?? '').trim(),
      server: (json['server'] as String? ?? '').trim(),
      surahTotal: (json['surah_total'] as num?)?.toInt() ?? parsedSurahs.length,
      surahList: parsedSurahs,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'server': server,
        'surah_total': surahTotal,
        'surah_list': surahList.join(','),
      };
}

class Mp3QuranReciter {
  const Mp3QuranReciter({
    required this.id,
    required this.name,
    required this.letter,
    required this.moshafs,
  });

  final int id;
  final String name;
  final String letter;
  final List<Mp3QuranMoshaf> moshafs;

  String get searchName => normalizeArabicSearchText(name);

  bool matchesRiwayah(String filter) {
    if (filter == 'الكل') return true;
    return moshafs.any((m) => m.riwayahBucket == filter);
  }

  Mp3QuranMoshaf? get primaryMoshaf => moshafs.isNotEmpty ? moshafs.first : null;

  factory Mp3QuranReciter.fromJson(Map<String, dynamic> json) {
    final rawMoshafs = (json['moshaf'] as List<dynamic>? ?? const [])
        .map((e) => Mp3QuranMoshaf.fromJson(e as Map<String, dynamic>))
        .where((m) => m.server.startsWith('https://') && m.surahList.isNotEmpty)
        .toList(growable: false);
    return Mp3QuranReciter(
      id: (json['id'] as num).toInt(),
      name: (json['name'] as String? ?? '').trim(),
      letter: (json['letter'] as String? ?? '').trim(),
      moshafs: rawMoshafs,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'letter': letter,
        'moshaf': moshafs.map((m) => m.toJson()).toList(growable: false),
      };
}

enum AyahRepeatMode {
  off,
  ayahTimesN,
  page,
  surah,
  customRange;

  String get labelAr => switch (this) {
        off => 'بدون تكرار',
        ayahTimesN => 'تكرار كل آية',
        page => 'تكرار الصفحة',
        surah => 'تكرار السورة',
        customRange => 'تكرار نطاق آيات',
      };
}

class AyahRepeatConfig {
  const AyahRepeatConfig({
    this.mode = AyahRepeatMode.off,
    this.repeatCount = 3,
    this.rangeStartAya = 1,
    this.rangeEndAya = 7,
  });

  final AyahRepeatMode mode;
  final int repeatCount;
  final int rangeStartAya;
  final int rangeEndAya;

  AyahRepeatConfig copyWith({
    AyahRepeatMode? mode,
    int? repeatCount,
    int? rangeStartAya,
    int? rangeEndAya,
  }) {
    return AyahRepeatConfig(
      mode: mode ?? this.mode,
      repeatCount: (repeatCount ?? this.repeatCount).clamp(1, 20),
      rangeStartAya: (rangeStartAya ?? this.rangeStartAya).clamp(1, 286),
      rangeEndAya: (rangeEndAya ?? this.rangeEndAya).clamp(1, 286),
    );
  }
}

enum SurahRepeatMode {
  off,
  singleSurah,
  playlist;

  String get labelAr => switch (this) {
        off => 'بدون تكرار',
        singleSurah => 'تكرار السورة',
        playlist => 'تكرار القائمة',
      };
}

class AyahQueueItem {
  const AyahQueueItem({
    required this.sura,
    required this.aya,
    required this.page,
    required this.suraName,
  });

  final int sura;
  final int aya;
  final int page;
  final String suraName;

  String get key => '$sura:$aya';
}

/// Expands a base list of ayahs according to [config] for gapless playback.
/// - [AyahRepeatMode.ayahTimesN]: repeats each ayah `repeatCount` times in place.
/// - [AyahRepeatMode.page]: filters to [targetPage] (when provided); player loops queue.
/// - [AyahRepeatMode.customRange]: slices to `[rangeStartAya..rangeEndAya]` (inclusive) within [targetSura].
List<AyahQueueItem> expandAyahQueue(
  List<AyahQueueItem> baseItems,
  AyahRepeatConfig config, {
  int? targetPage,
  int? targetSura,
}) {
  if (baseItems.isEmpty) return const [];

  switch (config.mode) {
    case AyahRepeatMode.off:
    case AyahRepeatMode.surah:
      return List<AyahQueueItem>.unmodifiable(baseItems);
    case AyahRepeatMode.page:
      if (targetPage == null) return List<AyahQueueItem>.unmodifiable(baseItems);
      final onPage = baseItems.where((e) => e.page == targetPage).toList();
      return List<AyahQueueItem>.unmodifiable(
        onPage.isNotEmpty ? onPage : baseItems,
      );
    case AyahRepeatMode.customRange:
      final lo = config.rangeStartAya <= config.rangeEndAya
          ? config.rangeStartAya
          : config.rangeEndAya;
      final hi = config.rangeStartAya <= config.rangeEndAya
          ? config.rangeEndAya
          : config.rangeStartAya;
      final sliced = baseItems.where((e) {
        final suraOk = targetSura == null || e.sura == targetSura;
        return suraOk && e.aya >= lo && e.aya <= hi;
      }).toList();
      return List<AyahQueueItem>.unmodifiable(
        sliced.isNotEmpty ? sliced : baseItems,
      );
    case AyahRepeatMode.ayahTimesN:
      final count = config.repeatCount.clamp(1, 20);
      final expanded = <AyahQueueItem>[];
      for (final item in baseItems) {
        for (var i = 0; i < count; i++) {
          expanded.add(item);
        }
      }
      return List<AyahQueueItem>.unmodifiable(expanded);
  }
}

enum AudioPlaybackMode {
  idle,
  ayahReadAlong,
  fullSurah,
}

class AudioPlayerSnapshot {
  const AudioPlayerSnapshot({
    this.mode = AudioPlaybackMode.idle,
    this.isPlaying = false,
    this.isBuffering = false,
    this.isPreparingDownload = false,
    this.prepareStatusText,
    this.position = Duration.zero,
    this.duration = Duration.zero,
    this.speed = 1.0,
    this.activeSura,
    this.activeAya,
    this.activePage,
    this.activeSuraName = '',
    this.activeReciterName = '',
    this.activeRiwayah = '',
    this.activeReciterId,
    this.activeMoshafId,
    this.ayahRepeat = const AyahRepeatConfig(),
    this.surahRepeat = SurahRepeatMode.off,
    this.sleepTimerEndsAt,
    this.errorMessage,
  });

  final AudioPlaybackMode mode;
  final bool isPlaying;
  final bool isBuffering;
  final bool isPreparingDownload;
  final String? prepareStatusText;
  final Duration position;
  final Duration duration;
  final double speed;
  final int? activeSura;
  final int? activeAya;
  final int? activePage;
  final String activeSuraName;
  final String activeReciterName;
  final String activeRiwayah;
  final int? activeReciterId;
  final int? activeMoshafId;
  final AyahRepeatConfig ayahRepeat;
  final SurahRepeatMode surahRepeat;
  final DateTime? sleepTimerEndsAt;
  final String? errorMessage;

  bool get isActive => mode != AudioPlaybackMode.idle;

  Duration? get sleepRemaining {
    if (sleepTimerEndsAt == null) return null;
    final diff = sleepTimerEndsAt!.difference(DateTime.now());
    return diff.isNegative ? Duration.zero : diff;
  }

  AudioPlayerSnapshot copyWith({
    AudioPlaybackMode? mode,
    bool? isPlaying,
    bool? isBuffering,
    bool? isPreparingDownload,
    String? prepareStatusText,
    bool clearPrepareStatus = false,
    Duration? position,
    Duration? duration,
    double? speed,
    int? activeSura,
    int? activeAya,
    int? activePage,
    String? activeSuraName,
    String? activeReciterName,
    String? activeRiwayah,
    int? activeReciterId,
    int? activeMoshafId,
    AyahRepeatConfig? ayahRepeat,
    SurahRepeatMode? surahRepeat,
    DateTime? sleepTimerEndsAt,
    bool clearSleepTimer = false,
    String? errorMessage,
    bool clearError = false,
  }) {
    return AudioPlayerSnapshot(
      mode: mode ?? this.mode,
      isPlaying: isPlaying ?? this.isPlaying,
      isBuffering: isBuffering ?? this.isBuffering,
      isPreparingDownload: isPreparingDownload ?? this.isPreparingDownload,
      prepareStatusText: clearPrepareStatus
          ? null
          : (prepareStatusText ?? this.prepareStatusText),
      position: position ?? this.position,
      duration: duration ?? this.duration,
      speed: speed ?? this.speed,
      activeSura: activeSura ?? this.activeSura,
      activeAya: activeAya ?? this.activeAya,
      activePage: activePage ?? this.activePage,
      activeSuraName: activeSuraName ?? this.activeSuraName,
      activeReciterName: activeReciterName ?? this.activeReciterName,
      activeRiwayah: activeRiwayah ?? this.activeRiwayah,
      activeReciterId: activeReciterId ?? this.activeReciterId,
      activeMoshafId: activeMoshafId ?? this.activeMoshafId,
      ayahRepeat: ayahRepeat ?? this.ayahRepeat,
      surahRepeat: surahRepeat ?? this.surahRepeat,
      sleepTimerEndsAt:
          clearSleepTimer ? null : (sleepTimerEndsAt ?? this.sleepTimerEndsAt),
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
    );
  }
}

class AudioDownloadState {
  const AudioDownloadState({
    required this.taskId,
    required this.label,
    required this.completedItems,
    required this.totalItems,
    this.itemProgress = 0.0,
    this.isRunning = false,
    this.isPaused = false,
    this.error,
  });

  final String taskId;
  final String label;
  final int completedItems;
  final int totalItems;
  final double itemProgress;
  final bool isRunning;
  final bool isPaused;
  final String? error;

  double get overallProgress {
    if (totalItems <= 0) return 0;
    return ((completedItems + itemProgress) / totalItems).clamp(0.0, 1.0);
  }
}
