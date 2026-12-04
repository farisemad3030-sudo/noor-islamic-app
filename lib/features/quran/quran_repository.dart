import 'dart:async';
import 'dart:collection';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:sqlite3/sqlite3.dart';

import 'quran_models.dart';

/// Offline repository backed by `assets/data/quran.db` and
/// `assets/data/mushaf_layout.db` via `sqlite3` (including FTS5 full-text search).
class QuranRepository {
  QuranRepository({
    this.overrideQuranDbPath,
    this.overrideMushafDbPath,
  });

  final String? overrideQuranDbPath;
  final String? overrideMushafDbPath;

  Database? _quranDb;
  Database? _mushafDb;
  Future<void>? _initFuture;
  List<SurahInfo>? _cachedSurahs;
  Map<int, String>? _cachedSuraNames;

  /// Bounded LRU cache (max 24 Mushaf pages, ~360 KB) for 0ms consecutive swipes
  /// while keeping total RAM strictly bounded.
  static const int _maxCachedMushafPages = 24;
  final LinkedHashMap<int, MushafPageData> _mushafPageCache =
      LinkedHashMap<int, MushafPageData>();

  MushafPageData? getCachedMushafPageSync(int pageNumber) {
    final safePage = pageNumber.clamp(1, 604);
    final hit = _mushafPageCache.remove(safePage);
    if (hit != null) {
      _mushafPageCache[safePage] = hit;
    }
    return hit;
  }

  /// Warms ±2 neighbor pages into the bounded LRU cache off the critical swipe frame.
  void prefetchNeighborPages(int pageNumber) {
    for (final target in [
      pageNumber + 1,
      pageNumber - 1,
      pageNumber + 2,
      pageNumber - 2,
    ]) {
      if (target >= 1 &&
          target <= 604 &&
          !_mushafPageCache.containsKey(target)) {
        unawaited(getMushafPage(target));
      }
    }
  }

  Future<void> ensureInitialized() {
    return _initFuture ??= _openDatabases();
  }

  Future<void> _openDatabases() async {
    if (_quranDb != null && _mushafDb != null) return;

    final String quranPath;
    final String mushafPath;

    if (overrideQuranDbPath != null && overrideMushafDbPath != null) {
      quranPath = overrideQuranDbPath!;
      mushafPath = overrideMushafDbPath!;
    } else {
      final supportDir = await getApplicationSupportDirectory();
      final dbDir = Directory(p.join(supportDir.path, 'noor_db'))
        ..createSync(recursive: true);
      final manifestFiles = await _loadManifestFiles();
      quranPath = await _copyAssetIfNeeded(
        assetPath: 'assets/data/quran.db',
        targetFile: File(p.join(dbDir.path, 'quran.db')),
        manifestMeta: manifestFiles['assets/data/quran.db'],
      );
      mushafPath = await _copyAssetIfNeeded(
        assetPath: 'assets/data/mushaf_layout.db',
        targetFile: File(p.join(dbDir.path, 'mushaf_layout.db')),
        manifestMeta: manifestFiles['assets/data/mushaf_layout.db'],
      );
    }

    _quranDb = sqlite3.open(quranPath, mode: OpenMode.readOnly);
    _mushafDb = sqlite3.open(mushafPath, mode: OpenMode.readOnly);
  }

  Future<Map<String, Map<String, dynamic>>> _loadManifestFiles() async {
    try {
      final raw = await rootBundle.loadString('assets/data/MANIFEST.json');
      final decoded = jsonDecode(raw) as Map<String, dynamic>;
      final files = decoded['files'] as Map<String, dynamic>? ?? const {};
      return {
        for (final entry in files.entries)
          if (entry.value is Map<String, dynamic>)
            entry.key: entry.value as Map<String, dynamic>,
      };
    } catch (_) {
      return const {};
    }
  }

  Future<String> _copyAssetIfNeeded({
    required String assetPath,
    required File targetFile,
    Map<String, dynamic>? manifestMeta,
  }) async {
    final stampFile = File('${targetFile.path}.stamp');
    final expectedSha = manifestMeta?['sha256'] as String?;
    final expectedBytes = (manifestMeta?['bytes'] as num?)?.toInt();
    final expectedStamp = (expectedSha != null && expectedBytes != null)
        ? '$expectedSha:$expectedBytes'
        : null;

    // Fast path: skip loading 11.5 MB of DB assets from rootBundle when stamp + length match.
    if (expectedStamp != null &&
        targetFile.existsSync() &&
        targetFile.lengthSync() == expectedBytes &&
        stampFile.existsSync() &&
        stampFile.readAsStringSync().trim() == expectedStamp) {
      return targetFile.path;
    }

    final data = await rootBundle.load(assetPath);
    final bytes = data.buffer.asUint8List(
      data.offsetInBytes,
      data.lengthInBytes,
    );
    if (expectedStamp == null &&
        targetFile.existsSync() &&
        targetFile.lengthSync() == bytes.length) {
      return targetFile.path;
    }
    final tmp = File('${targetFile.path}.tmp');
    await tmp.writeAsBytes(bytes, flush: true);
    if (targetFile.existsSync()) {
      targetFile.deleteSync();
    }
    await tmp.rename(targetFile.path);
    if (expectedStamp != null) {
      await stampFile.writeAsString(expectedStamp, flush: true);
    }
    return targetFile.path;
  }

  void dispose() {
    _quranDb?.close();
    _mushafDb?.close();
    _quranDb = null;
    _mushafDb = null;
  }

  Future<List<SurahInfo>> getSurahs() async {
    await ensureInitialized();
    if (_cachedSurahs != null) return _cachedSurahs!;

    final rows = _quranDb!.select('''
      SELECT s.idx, s.ayas, s.start, s.name, s.tname, s.ename, s.type, s.revel_order, s.rukus,
             COALESCE((SELECT MIN(a.page) FROM ayah a WHERE a.sura = s.idx), 1) AS start_page
      FROM sura s
      ORDER BY s.idx ASC
    ''');
    final list = rows.map((r) {
      return SurahInfo(
        idx: r['idx'] as int,
        ayas: r['ayas'] as int,
        start: r['start'] as int,
        name: r['name'] as String,
        tname: r['tname'] as String,
        ename: r['ename'] as String,
        type: r['type'] as String,
        revelOrder: r['revel_order'] as int,
        rukus: r['rukus'] as int,
        startPage: r['start_page'] as int,
      );
    }).toList(growable: false);

    _cachedSurahs = list;
    _cachedSuraNames = {for (final s in list) s.idx: s.name};
    return list;
  }

  Future<Map<int, String>> _getSuraNames() async {
    if (_cachedSuraNames != null) return _cachedSuraNames!;
    await getSurahs();
    return _cachedSuraNames!;
  }

  Future<List<JuzInfo>> getJuzs() async {
    await ensureInitialized();
    final rows = _quranDb!.select('''
      SELECT j.idx, j.sura, j.aya, s.name AS sura_name, a.page
      FROM juz j
      JOIN sura s ON s.idx = j.sura
      JOIN ayah a ON a.sura = j.sura AND a.aya = j.aya
      ORDER BY j.idx ASC
    ''');
    return rows.map((r) {
      return JuzInfo(
        idx: r['idx'] as int,
        sura: r['sura'] as int,
        aya: r['aya'] as int,
        suraName: r['sura_name'] as String,
        page: r['page'] as int,
      );
    }).toList(growable: false);
  }

  Future<List<HizbQuarterInfo>> getHizbs() async {
    await ensureInitialized();
    // 60 Hizb anchors (every 4th quarter starting at quarter 1).
    final rows = _quranDb!.select('''
      SELECT h.idx, h.sura, h.aya, s.name AS sura_name, a.page, a.juz
      FROM hizb h
      JOIN sura s ON s.idx = h.sura
      JOIN ayah a ON a.sura = h.sura AND a.aya = h.aya
      WHERE ((h.idx - 1) % 4) = 0
      ORDER BY h.idx ASC
    ''');
    return rows.map((r) {
      return HizbQuarterInfo(
        quarterIdx: r['idx'] as int,
        sura: r['sura'] as int,
        aya: r['aya'] as int,
        suraName: r['sura_name'] as String,
        page: r['page'] as int,
        juz: r['juz'] as int,
      );
    }).toList(growable: false);
  }

  Future<List<AyahItem>> getSurahAyahs(int sura) async {
    await ensureInitialized();
    final rows = _quranDb!.select('''
      SELECT a.sura, a.aya, a.page, a.juz, a.hizb, a.sajda, a.text_uthmani, a.text_simple,
             s.name AS sura_name
      FROM ayah a
      JOIN sura s ON s.idx = a.sura
      WHERE a.sura = ?
      ORDER BY a.aya ASC
    ''', [sura]);
    return rows.map(_rowToAyah).toList(growable: false);
  }

  Future<List<AyahItem>> getPageAyahs(int page) async {
    await ensureInitialized();
    final rows = _quranDb!.select('''
      SELECT a.sura, a.aya, a.page, a.juz, a.hizb, a.sajda, a.text_uthmani, a.text_simple,
             s.name AS sura_name
      FROM ayah a
      JOIN sura s ON s.idx = a.sura
      WHERE a.page = ?
      ORDER BY a.sura ASC, a.aya ASC
    ''', [page.clamp(1, 604)]);
    return rows.map(_rowToAyah).toList(growable: false);
  }

  Future<AyahItem?> getAyah(int sura, int aya) async {
    await ensureInitialized();
    final rows = _quranDb!.select('''
      SELECT a.sura, a.aya, a.page, a.juz, a.hizb, a.sajda, a.text_uthmani, a.text_simple,
             s.name AS sura_name
      FROM ayah a
      JOIN sura s ON s.idx = a.sura
      WHERE a.sura = ? AND a.aya = ?
      LIMIT 1
    ''', [sura, aya]);
    if (rows.isEmpty) return null;
    return _rowToAyah(rows.first);
  }

  Future<String> getTafsir(int sura, int aya) async {
    await ensureInitialized();
    final rows = _quranDb!.select(
      'SELECT text FROM tafsir WHERE sura = ? AND aya = ? LIMIT 1',
      [sura, aya],
    );
    if (rows.isEmpty) return '';
    return rows.first['text'] as String;
  }

  Future<int> getMushafPageForAyah(int sura, int aya) async {
    await ensureInitialized();
    final rows = _mushafDb!.select(
      'SELECT page_number FROM mushaf_token WHERE sura = ? AND aya = ? ORDER BY id ASC LIMIT 1',
      [sura, aya],
    );
    if (rows.isNotEmpty) {
      return rows.first['page_number'] as int;
    }
    final fallback = await getAyah(sura, aya);
    return fallback?.page ?? 1;
  }

  Future<MushafPageData> getMushafPage(int pageNumber) async {
    final safePage = pageNumber.clamp(1, 604);
    final cached = getCachedMushafPageSync(safePage);
    if (cached != null) return cached;

    await ensureInitialized();
    final suraNames = await _getSuraNames();

    final tokenRows = _mushafDb!.select('''
      SELECT line_number, sura, aya, position, char_type, code_v2, text_uthmani
      FROM mushaf_token
      WHERE page_number = ?
      ORDER BY line_number ASC, id ASC
    ''', [safePage]);

    final tokensByLine = <int, List<MushafToken>>{};
    final surasStarting = <int, int>{};
    final verseKeys = <(int, int)>{};

    for (final r in tokenRows) {
      final token = MushafToken(
        lineNumber: r['line_number'] as int,
        sura: r['sura'] as int,
        aya: r['aya'] as int,
        position: r['position'] as int,
        charType: r['char_type'] as String,
        codeV2: r['code_v2'] as String,
        textUthmani: r['text_uthmani'] as String,
      );
      tokensByLine.putIfAbsent(token.lineNumber, () => <MushafToken>[]).add(token);
      verseKeys.add((token.sura, token.aya));
      if (token.aya == 1 && token.position == 1 && !surasStarting.containsKey(token.sura)) {
        surasStarting[token.sura] = token.lineNumber;
      }
    }

    final ayahs = <AyahItem>[];
    if (verseKeys.isNotEmpty) {
      // Fast page-window query (~15 rows instead of 286 rows on Al-Baqarah)
      final candidateRows = _quranDb!.select('''
        SELECT a.sura, a.aya, a.page, a.juz, a.hizb, a.sajda, a.text_uthmani, a.text_simple,
               s.name AS sura_name
        FROM ayah a
        JOIN sura s ON s.idx = a.sura
        WHERE a.page BETWEEN ? AND ?
        ORDER BY a.sura ASC, a.aya ASC
      ''', [(safePage - 1).clamp(1, 604), (safePage + 1).clamp(1, 604)]);
      final foundKeys = <(int, int)>{};
      for (final row in candidateRows) {
        final s = row['sura'] as int;
        final a = row['aya'] as int;
        if (verseKeys.contains((s, a))) {
          ayahs.add(_rowToAyah(row));
          foundKeys.add((s, a));
        }
      }
      // Fallback if any boundary verse sits outside ±1 Tanzil page index
      if (foundKeys.length < verseKeys.length) {
        final minSura = verseKeys.map((k) => k.$1).reduce((a, b) => a < b ? a : b);
        final maxSura = verseKeys.map((k) => k.$1).reduce((a, b) => a > b ? a : b);
        final fallbackRows = _quranDb!.select('''
          SELECT a.sura, a.aya, a.page, a.juz, a.hizb, a.sajda, a.text_uthmani, a.text_simple,
                 s.name AS sura_name
          FROM ayah a
          JOIN sura s ON s.idx = a.sura
          WHERE a.sura BETWEEN ? AND ?
          ORDER BY a.sura ASC, a.aya ASC
        ''', [minSura, maxSura]);
        ayahs.clear();
        for (final row in fallbackRows) {
          final s = row['sura'] as int;
          final a = row['aya'] as int;
          if (verseKeys.contains((s, a))) {
            ayahs.add(_rowToAyah(row));
          }
        }
      }
    }

    final ayahBoxes = <MushafAyahBox>[];
    try {
      final boxRows = _mushafDb!.select('''
        SELECT line_number, sura, aya, min_x, min_y, max_x, max_y
        FROM mushaf_ayah_box
        WHERE page_number = ?
        ORDER BY id ASC
      ''', [safePage]);
      for (final r in boxRows) {
        ayahBoxes.add(
          MushafAyahBox(
            lineNumber: r['line_number'] as int,
            sura: r['sura'] as int,
            aya: r['aya'] as int,
            minX: (r['min_x'] as num).toDouble(),
            minY: (r['min_y'] as num).toDouble(),
            maxX: (r['max_x'] as num).toDouble(),
            maxY: (r['max_y'] as num).toDouble(),
          ),
        );
      }
    } catch (_) {
      // Graceful fallback to heuristic estimation if table absent
    }

    final firstAyah = ayahs.isNotEmpty ? ayahs.first : null;
    final built = MushafPageData(
      pageNumber: safePage,
      juz: firstAyah?.juz ?? 1,
      hizb: firstAyah?.hizb ?? 1,
      tokensByLine: tokensByLine,
      ayahs: ayahs,
      suraNames: suraNames,
      surasStartingOnPage: surasStarting,
      ayahBoxes: List<MushafAyahBox>.unmodifiable(ayahBoxes),
    );

    _mushafPageCache[safePage] = built;
    while (_mushafPageCache.length > _maxCachedMushafPages) {
      _mushafPageCache.remove(_mushafPageCache.keys.first);
    }
    return built;
  }

  /// Instant FTS5 prefix/term search across diacritic-stripped Quran ayahs.
  Future<List<QuranSearchHit>> searchAyahs(
    String rawQuery, {
    int limit = 80,
  }) async {
    await ensureInitialized();
    final normalized = normalizeArabicSearchText(rawQuery);
    if (normalized.isEmpty) return const [];

    final tokens = normalized
        .split(' ')
        .map((t) => t.replaceAll('"', '').trim())
        .where((t) => t.isNotEmpty)
        .toList(growable: false);
    if (tokens.isEmpty) return const [];

    final ftsQuery = tokens.map((t) => '"$t"*').join(' ');
    final rows = _quranDb!.select('''
      SELECT a.sura, a.aya, a.page, s.name AS sura_name, a.text_uthmani
      FROM ayah_fts
      JOIN ayah a ON a.id = ayah_fts.rowid
      JOIN sura s ON s.idx = a.sura
      WHERE ayah_fts MATCH ?
      ORDER BY a.sura ASC, a.aya ASC
      LIMIT ?
    ''', [ftsQuery, limit]);

    return rows.map((r) {
      return QuranSearchHit(
        sura: r['sura'] as int,
        aya: r['aya'] as int,
        page: r['page'] as int,
        suraName: r['sura_name'] as String,
        textUthmani: r['text_uthmani'] as String,
      );
    }).toList(growable: false);
  }

  AyahItem _rowToAyah(Row r) {
    return AyahItem(
      sura: r['sura'] as int,
      aya: r['aya'] as int,
      page: r['page'] as int,
      juz: r['juz'] as int,
      hizb: r['hizb'] as int,
      sajda: r['sajda'] as int,
      textUthmani: r['text_uthmani'] as String,
      textSimple: r['text_simple'] as String,
      suraName: r['sura_name'] as String? ?? '',
    );
  }
}
