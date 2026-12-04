import 'dart:async';
import 'dart:io';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:http/http.dart' as http;
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import 'audio_models.dart';

/// Offline audio storage & resumable downloader supporting:
///   - `audio/ayah/<reciterFolder>/SSSAAA.mp3` (§7.4.1 read-along)
///   - `audio/surah/<reciterId>_<moshafId>/SSS.mp3` (§7.5 full-surah library)
/// Features HTTP Range resume, Wi-Fi-only guard, free-space check, pause/resume/cancel,
/// and per-reciter/per-surah deletion.
class AudioDownloadService {
  AudioDownloadService({
    http.Client? httpClient,
    this.overrideRootDir,
  }) : _providedClient = httpClient;

  final http.Client? _providedClient;
  http.Client? _ownedClient;
  final Directory? overrideRootDir;
  Directory? _cachedRootDir;

  final StreamController<AudioDownloadState?> _progressController =
      StreamController<AudioDownloadState?>.broadcast();
  AudioDownloadState? _currentState;

  bool _cancelRequested = false;
  bool _pauseRequested = false;
  bool _isBatchRunning = false;

  Stream<AudioDownloadState?> get progressStream => _progressController.stream;
  AudioDownloadState? get currentState => _currentState;
  bool get isBusy => _isBatchRunning;

  http.Client get _client => _providedClient ?? (_ownedClient ??= http.Client());

  void _emit(AudioDownloadState? next) {
    _currentState = next;
    if (!_progressController.isClosed) {
      _progressController.add(next);
    }
  }

  Future<Directory> _rootDir() async {
    if (overrideRootDir != null) {
      overrideRootDir!.createSync(recursive: true);
      return overrideRootDir!;
    }
    if (_cachedRootDir != null) return _cachedRootDir!;
    final support = await getApplicationSupportDirectory();
    final dir = Directory(p.join(support.path, 'audio'))
      ..createSync(recursive: true);
    _cachedRootDir = dir;
    return dir;
  }

  String _safeFolderSegment(String raw) {
    final cleaned = raw.replaceAll(RegExp(r'[^A-Za-z0-9._-]'), '_');
    if (cleaned.isEmpty || cleaned == '.' || cleaned == '..') {
      return 'default_reciter';
    }
    return cleaned.replaceAll('..', '_');
  }

  Future<File> ayahFile(String reciterFolder, int sura, int aya) async {
    final root = await _rootDir();
    final dir = Directory(
      p.join(root.path, 'ayah', _safeFolderSegment(reciterFolder)),
    );
    return File(p.join(dir.path, buildEveryAyahFileName(sura, aya)));
  }

  Future<File> surahFile(int reciterId, int moshafId, int sura) async {
    final root = await _rootDir();
    final dir = Directory(p.join(root.path, 'surah', '${reciterId}_$moshafId'));
    final name = '${sura.clamp(1, 114).toString().padLeft(3, '0')}.mp3';
    return File(p.join(dir.path, name));
  }

  Future<bool> isAyahDownloaded(String reciterFolder, int sura, int aya) async {
    final f = await ayahFile(reciterFolder, sura, aya);
    return f.existsSync() && f.lengthSync() > 512;
  }

  Future<bool> isSurahDownloaded(int reciterId, int moshafId, int sura) async {
    final f = await surahFile(reciterId, moshafId, sura);
    return f.existsSync() && f.lengthSync() > 1024;
  }

  Future<Set<int>> getDownloadedSurahs(int reciterId, int moshafId) async {
    final root = await _rootDir();
    final dir = Directory(p.join(root.path, 'surah', '${reciterId}_$moshafId'));
    if (!dir.existsSync()) return const {};
    final set = <int>{};
    for (final entity in dir.listSync(followLinks: false)) {
      if (entity is File &&
          entity.path.endsWith('.mp3') &&
          entity.lengthSync() > 1024) {
        final base = p.basenameWithoutExtension(entity.path);
        final numVal = int.tryParse(base);
        if (numVal != null && numVal >= 1 && numVal <= 114) {
          set.add(numVal);
        }
      }
    }
    return set;
  }

  Future<int> getAyahReciterBytes(String reciterFolder) async {
    final root = await _rootDir();
    final dir = Directory(
      p.join(root.path, 'ayah', _safeFolderSegment(reciterFolder)),
    );
    return _directoryBytes(dir);
  }

  Future<int> getSurahReciterBytes(int reciterId, int moshafId) async {
    final root = await _rootDir();
    final dir = Directory(p.join(root.path, 'surah', '${reciterId}_$moshafId'));
    return _directoryBytes(dir);
  }

  int _directoryBytes(Directory dir) {
    if (!dir.existsSync()) return 0;
    var total = 0;
    for (final entity in dir.listSync(recursive: true, followLinks: false)) {
      if (entity is File) {
        total += entity.lengthSync();
      }
    }
    return total;
  }

  Future<void> deleteSurahFile(int reciterId, int moshafId, int sura) async {
    final f = await surahFile(reciterId, moshafId, sura);
    if (f.existsSync()) await f.delete();
    final part = File('${f.path}.part');
    if (part.existsSync()) await part.delete();
  }

  Future<void> deleteSurahReciter(int reciterId, int moshafId) async {
    final root = await _rootDir();
    final dir = Directory(p.join(root.path, 'surah', '${reciterId}_$moshafId'));
    if (dir.existsSync()) await dir.delete(recursive: true);
  }

  Future<void> deleteAyahReciter(String reciterFolder) async {
    final root = await _rootDir();
    final dir = Directory(
      p.join(root.path, 'ayah', _safeFolderSegment(reciterFolder)),
    );
    if (dir.existsSync()) await dir.delete(recursive: true);
  }

  /// Checks Wi-Fi connectivity when [wifiOnly] is enabled.
  Future<String?> checkNetworkPolicy({required bool wifiOnly}) async {
    try {
      final results = await Connectivity().checkConnectivity();
      if (results.contains(ConnectivityResult.none) && results.length == 1) {
        return 'لا يوجد اتصال بالإنترنت حالياً.';
      }
      if (wifiOnly &&
          !results.contains(ConnectivityResult.wifi) &&
          !results.contains(ConnectivityResult.ethernet)) {
        return 'خيار التحميل عبر Wi-Fi فقط مفعّل. اتصل بشبكة Wi-Fi أو عطّل الخيار.';
      }
    } catch (_) {
      // Allow proceeding in headless/test environments without Connectivity plugin.
    }
    return null;
  }

  /// Best-effort free disk space check in MB on Linux/Android.
  Future<int?> getFreeSpaceMb() async {
    try {
      final root = await _rootDir();
      final res = await Process.run('df', ['-k', root.path]);
      if (res.exitCode == 0) {
        final lines = (res.stdout as String).trim().split('\n');
        if (lines.length >= 2) {
          final cols = lines.last.trim().split(RegExp(r'\s+'));
          if (cols.length >= 4) {
            final availKb = int.tryParse(cols[3]);
            if (availKb != null) return availKb ~/ 1024;
          }
        }
      }
    } catch (_) {
      // Fallback: unknown free space
    }
    return null;
  }

  void pauseActiveDownload() {
    _pauseRequested = true;
    final cur = _currentState;
    if (cur != null && cur.isRunning) {
      _emit(
        AudioDownloadState(
          taskId: cur.taskId,
          label: cur.label,
          completedItems: cur.completedItems,
          totalItems: cur.totalItems,
          itemProgress: cur.itemProgress,
          isRunning: false,
          isPaused: true,
        ),
      );
    }
  }

  void cancelActiveDownload() {
    _cancelRequested = true;
    _pauseRequested = false;
    _emit(null);
  }

  /// Downloads a single MP3 file with HTTP Range resume support.
  Future<bool> downloadFileWithResume({
    required Uri url,
    required File destination,
    void Function(double fraction)? onFraction,
  }) async {
    if (destination.existsSync() && destination.lengthSync() > 1024) {
      onFraction?.call(1.0);
      return true;
    }
    destination.parent.createSync(recursive: true);
    final partFile = File('${destination.path}.part');
    final existingBytes = partFile.existsSync() ? partFile.lengthSync() : 0;

    final request = http.Request('GET', url);
    request.headers['User-Agent'] = 'NoorApp/1.0';
    if (existingBytes > 0) {
      request.headers['Range'] = 'bytes=$existingBytes-';
    }

    final response = await _client.send(request).timeout(
      const Duration(seconds: 30),
    );
    if (response.statusCode == 416 && existingBytes > 0) {
      // Stale/corrupt .part file exceeded remote size — delete & retry once cleanly.
      await response.stream.drain<void>();
      if (partFile.existsSync()) partFile.deleteSync();
      return downloadFileWithResume(
        url: url,
        destination: destination,
        onFraction: onFraction,
      );
    }
    if (response.statusCode != 200 && response.statusCode != 206) {
      await response.stream.drain<void>();
      return false;
    }

    final isResume = response.statusCode == 206 && existingBytes > 0;
    final contentLength = response.contentLength ?? 0;
    final totalBytes = isResume ? existingBytes + contentLength : contentLength;
    var received = isResume ? existingBytes : 0;

    final sink = partFile.openWrite(
      mode: isResume ? FileMode.append : FileMode.write,
    );
    try {
      await for (final chunk in response.stream) {
        if (_cancelRequested || _pauseRequested) {
          await sink.flush();
          await sink.close();
          if (_cancelRequested && partFile.existsSync()) {
            partFile.deleteSync();
          }
          return false;
        }
        sink.add(chunk);
        received += chunk.length;
        if (totalBytes > 0) {
          onFraction?.call((received / totalBytes).clamp(0.0, 1.0));
        }
      }
      await sink.flush();
      await sink.close();
    } catch (_) {
      await sink.close();
      rethrow;
    }

    if (!partFile.existsSync() || partFile.lengthSync() < 512) {
      return false;
    }
    if (destination.existsSync()) destination.deleteSync();
    await partFile.rename(destination.path);
    onFraction?.call(1.0);
    return true;
  }

  /// Downloads a batch of ayah MP3s (single surah or whole mushaf) for [reciter].
  Future<String?> downloadAyahBatch({
    required AyahReciter reciter,
    required List<(int sura, int aya)> ayahs,
    required String label,
    required bool wifiOnly,
    int requiredFreeMb = 30,
  }) async {
    if (_isBatchRunning) {
      return 'يوجد تحميل جارٍ بالفعل. أوقفه أولاً أو انتظر اكتماله.';
    }
    final policyErr = await checkNetworkPolicy(wifiOnly: wifiOnly);
    if (policyErr != null) return policyErr;

    final freeMb = await getFreeSpaceMb();
    if (freeMb != null && freeMb < requiredFreeMb) {
      return 'المساحة الفارغة غير كافية ($freeMb ميجابايت متاح، مطلوب على الأقل $requiredFreeMb ميجابايت).';
    }

    _isBatchRunning = true;
    _cancelRequested = false;
    _pauseRequested = false;
    final taskId = 'ayah_${reciter.id}_${ayahs.length}';

    var done = 0;
    try {
      _emit(
        AudioDownloadState(
          taskId: taskId,
          label: label,
          completedItems: 0,
          totalItems: ayahs.length,
          isRunning: true,
        ),
      );

      for (final (sura, aya) in ayahs) {
        if (_cancelRequested || _pauseRequested) break;
        final dest = await ayahFile(reciter.folder, sura, aya);
        final ok = await downloadFileWithResume(
          url: Uri.parse(reciter.ayahUrl(sura, aya)),
          destination: dest,
          onFraction: (f) {
            _emit(
              AudioDownloadState(
                taskId: taskId,
                label: label,
                completedItems: done,
                totalItems: ayahs.length,
                itemProgress: f,
                isRunning: true,
              ),
            );
          },
        );
        if (!ok) {
          if (_pauseRequested) return 'تم إيقاف التحميل مؤقتاً (يمكنك الاستئناف لاحقاً).';
          if (_cancelRequested) return null;
          _emit(null);
          return 'تعذّر تحميل الآية $sura:$aya. تحقق من الاتصال بالإنترنت.';
        }
        done++;
        _emit(
          AudioDownloadState(
            taskId: taskId,
            label: label,
            completedItems: done,
            totalItems: ayahs.length,
            isRunning: true,
          ),
        );
      }

      if (!_pauseRequested) _emit(null);
      return null;
    } finally {
      _isBatchRunning = false;
    }
  }

  /// Downloads one or more full surah MP3s for [reciter] + [moshaf].
  Future<String?> downloadFullSurahs({
    required Mp3QuranReciter reciter,
    required Mp3QuranMoshaf moshaf,
    required List<int> surahs,
    required String label,
    required bool wifiOnly,
    int requiredFreeMb = 25,
  }) async {
    if (_isBatchRunning) {
      return 'يوجد تحميل جارٍ بالفعل. أوقفه أولاً أو انتظر اكتماله.';
    }
    final policyErr = await checkNetworkPolicy(wifiOnly: wifiOnly);
    if (policyErr != null) return policyErr;

    final freeMb = await getFreeSpaceMb();
    if (freeMb != null && freeMb < requiredFreeMb) {
      return 'المساحة الفارغة غير كافية ($freeMb ميجابايت متاح، مطلوب على الأقل $requiredFreeMb ميجابايت).';
    }

    _isBatchRunning = true;
    _cancelRequested = false;
    _pauseRequested = false;
    final taskId = 'surah_${reciter.id}_${moshaf.id}';

    var done = 0;
    try {
      _emit(
        AudioDownloadState(
          taskId: taskId,
          label: label,
          completedItems: 0,
          totalItems: surahs.length,
          isRunning: true,
        ),
      );

      for (final sura in surahs) {
        if (_cancelRequested || _pauseRequested) break;
        final dest = await surahFile(reciter.id, moshaf.id, sura);
        final ok = await downloadFileWithResume(
          url: Uri.parse(moshaf.surahUrl(sura)),
          destination: dest,
          onFraction: (f) {
            _emit(
              AudioDownloadState(
                taskId: taskId,
                label: label,
                completedItems: done,
                totalItems: surahs.length,
                itemProgress: f,
                isRunning: true,
              ),
            );
          },
        );
        if (!ok) {
          if (_pauseRequested) return 'تم إيقاف التحميل مؤقتاً (يمكنك الاستئناف لاحقاً).';
          if (_cancelRequested) return null;
          _emit(null);
          return 'تعذّر تحميل سورة رقم $sura. تحقق من الاتصال بالإنترنت.';
        }
        done++;
        _emit(
          AudioDownloadState(
            taskId: taskId,
            label: label,
            completedItems: done,
            totalItems: surahs.length,
            isRunning: true,
          ),
        );
      }

      if (!_pauseRequested) _emit(null);
      return null;
    } finally {
      _isBatchRunning = false;
    }
  }

  void dispose() {
    _ownedClient?.close();
    _ownedClient = null;
    _progressController.close();
  }
}
