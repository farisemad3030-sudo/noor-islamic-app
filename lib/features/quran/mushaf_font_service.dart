import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

enum MushafFontStatus {
  ready,
  offlineFallback,
}

class MushafFontResult {
  const MushafFontResult({
    required this.page,
    required this.familyName,
    required this.status,
  });

  final int page;
  final String familyName;
  final MushafFontStatus status;
}

/// Manages on-demand downloading, local caching, and Flutter engine registration
/// of per-page QPC V2 KFGQPC Madinah Mushaf fonts (`p{page}.ttf`).
class MushafFontService {
  MushafFontService({
    http.Client? httpClient,
    this.enableDownloads = true,
    this.overrideFontDir,
  }) : _providedClient = httpClient;

  static const _cdnTemplate =
      'https://static-cdn.tarteel.ai/qul/fonts/quran_fonts/v2/ttf/p{page}.ttf';

  final http.Client? _providedClient;
  http.Client? _ownedClient;
  final bool enableDownloads;
  final Directory? overrideFontDir;

  http.Client get _httpClient =>
      _providedClient ?? (_ownedClient ??= http.Client());
  final Set<int> _loadedPages = <int>{};
  final Map<int, Future<MushafFontResult>> _inFlight = {};
  Directory? _fontDir;

  static String fontFamilyForPage(int page) => 'QpcPage_$page';

  /// Synchronous fast-path check so already-loaded pages render on frame 0
  /// without any AsyncLoading flicker during PageView swipes.
  MushafFontResult? getLoadedSync(int page) {
    final safePage = page.clamp(1, 604);
    if (!enableDownloads) {
      return MushafFontResult(
        page: safePage,
        familyName: 'Amiri',
        status: MushafFontStatus.offlineFallback,
      );
    }
    if (_loadedPages.contains(safePage)) {
      return MushafFontResult(
        page: safePage,
        familyName: fontFamilyForPage(safePage),
        status: MushafFontStatus.ready,
      );
    }
    return null;
  }

  Future<Directory> _getFontDir() async {
    if (overrideFontDir != null) {
      overrideFontDir!.createSync(recursive: true);
      return overrideFontDir!;
    }
    if (_fontDir != null) return _fontDir!;
    final support = await getApplicationSupportDirectory();
    final dir = Directory(p.join(support.path, 'mushaf_fonts', 'v2'))
      ..createSync(recursive: true);
    _fontDir = dir;
    return dir;
  }

  Future<bool> isPageCached(int page) async {
    if (!enableDownloads) return false;
    final dir = await _getFontDir();
    final f = File(p.join(dir.path, 'p$page.ttf'));
    return f.existsSync() && f.lengthSync() > 1024;
  }

  Future<int> countCachedPages() async {
    if (!enableDownloads) return 0;
    final dir = await _getFontDir();
    var count = 0;
    for (final entity in dir.listSync(followLinks: false)) {
      if (entity is File &&
          entity.path.endsWith('.ttf') &&
          entity.lengthSync() > 1024) {
        count++;
      }
    }
    return count;
  }

  /// Ensures [page]'s QPC V2 font is cached locally and loaded into [FontLoader].
  /// Returns [MushafFontStatus.offlineFallback] cleanly when offline before caching.
  Future<MushafFontResult> ensurePageFontLoaded(int page) {
    final safePage = page.clamp(1, 604);
    if (!enableDownloads) {
      return Future.value(
        MushafFontResult(
          page: safePage,
          familyName: 'Amiri',
          status: MushafFontStatus.offlineFallback,
        ),
      );
    }
    final family = fontFamilyForPage(safePage);
    if (_loadedPages.contains(safePage)) {
      return Future.value(
        MushafFontResult(
          page: safePage,
          familyName: family,
          status: MushafFontStatus.ready,
        ),
      );
    }
    final existing = _inFlight[safePage];
    if (existing != null) return existing;
    final future = () async {
      try {
        return await _loadOrDownload(safePage);
      } finally {
        _inFlight.remove(safePage);
      }
    }();
    _inFlight[safePage] = future;
    return future;
  }

  /// Downloads and atomically caches [page]'s QPC V2 `.ttf` font file to disk
  /// WITHOUT registering it in Flutter's [FontLoader], preventing unbounded native
  /// font-memory growth during 604-page bulk offline downloads.
  Future<bool> downloadPageToDisk(int page) async {
    final safePage = page.clamp(1, 604);
    if (!enableDownloads) return false;
    try {
      final dir = await _getFontDir();
      final file = File(p.join(dir.path, 'p$safePage.ttf'));
      if (await file.exists() && await file.length() > 1024) {
        return true;
      }
      final uri = Uri.parse(_cdnTemplate.replaceAll('{page}', '$safePage'));
      final response = await _httpClient
          .get(uri, headers: {'User-Agent': 'NoorApp/1.0'})
          .timeout(const Duration(seconds: 20));
      if (response.statusCode != 200 || !_isValidSfnt(response.bodyBytes)) {
        return false;
      }
      final tmp = File('${file.path}.tmp');
      await tmp.writeAsBytes(response.bodyBytes, flush: true);
      if (file.existsSync()) file.deleteSync();
      await tmp.rename(file.path);
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<MushafFontResult> _loadOrDownload(int page) async {
    final family = fontFamilyForPage(page);
    try {
      final dir = await _getFontDir();
      final file = File(p.join(dir.path, 'p$page.ttf'));
      if (!(await file.exists() && await file.length() > 1024)) {
        final ok = await downloadPageToDisk(page);
        if (!ok) {
          return MushafFontResult(
            page: page,
            familyName: 'Amiri',
            status: MushafFontStatus.offlineFallback,
          );
        }
      }

      final bytes = await file.readAsBytes();
      if (!_isValidSfnt(bytes)) {
        return MushafFontResult(
          page: page,
          familyName: 'Amiri',
          status: MushafFontStatus.offlineFallback,
        );
      }

      final loader = FontLoader(family)
        ..addFont(Future<ByteData>.value(ByteData.sublistView(bytes)));
      await loader.load();
      _loadedPages.add(page);
      return MushafFontResult(
        page: page,
        familyName: family,
        status: MushafFontStatus.ready,
      );
    } catch (_) {
      return MushafFontResult(
        page: page,
        familyName: 'Amiri',
        status: MushafFontStatus.offlineFallback,
      );
    }
  }

  /// Prefetches ±2 neighbor pages silently so rapid consecutive page flips render on frame 0.
  void prefetchNeighbors(int page) {
    if (!enableDownloads) return;
    for (final target in [page + 1, page - 1, page + 2, page - 2]) {
      if (target >= 1 && target <= 604 && !_loadedPages.contains(target)) {
        unawaited(ensurePageFontLoaded(target));
      }
    }
  }

  /// Downloads all 604 page fonts to disk for 100% offline Madinah Mushaf use
  /// without loading all 604 font families into Skia/Impeller native RAM.
  Future<int> downloadAllPages({
    required void Function(int done, int total) onProgress,
    bool Function()? isCancelled,
  }) async {
    const total = 604;
    var done = 0;
    const batchSize = 4;
    for (var start = 1; start <= total; start += batchSize) {
      if (isCancelled?.call() == true) break;
      final end = (start + batchSize - 1).clamp(1, total);
      final futures = <Future<bool>>[];
      for (var pNum = start; pNum <= end; pNum++) {
        futures.add(downloadPageToDisk(pNum));
      }
      await Future.wait(futures);
      done = end;
      onProgress(done, total);
    }
    return countCachedPages();
  }

  static bool _isValidSfnt(List<int> bytes) {
    if (bytes.length < 1024) return false;
    final b0 = bytes[0], b1 = bytes[1], b2 = bytes[2], b3 = bytes[3];
    final isTtf = b0 == 0x00 && b1 == 0x01 && b2 == 0x00 && b3 == 0x00;
    final isOtf = b0 == 0x4F && b1 == 0x54 && b2 == 0x54 && b3 == 0x4F;
    return isTtf || isOtf;
  }

  void dispose() {
    _ownedClient?.close();
    _ownedClient = null;
  }
}
