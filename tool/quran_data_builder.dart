import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:sqlite3/sqlite3.dart';
import 'package:xml/xml.dart';
import 'package:yaml/yaml.dart';

/// Builds and cross-checks Phase 4 offline databases:
///   - `assets/data/quran.db` (Tanzil Uthmani + Simple Clean + metadata + FTS5 + Tafsir al-Muyassar)
///   - `assets/data/mushaf_layout.db` (604-page 15-line QPC V2 Madinah Mushaf glyph & line tokens)
Future<QuranBuildSummary> buildAndVerifyQuranAssets({
  required Directory root,
  required YamlMap sourcesYaml,
  required bool offline,
}) async {
  final quranCfg = sourcesYaml['quran'] as YamlMap;
  final mushafCfg = sourcesYaml['mushaf_layout'] as YamlMap;

  final dataDir = Directory('${root.path}/assets/data')
    ..createSync(recursive: true);
  final cacheDir = Directory('${root.path}/.dart_tool/noor_raw_cache')
    ..createSync(recursive: true);
  final quranDbFile = File('${dataDir.path}/quran.db');
  final mushafDbFile = File('${dataDir.path}/mushaf_layout.db');

  final expectedSuras = quranCfg['expected_suras'] as int;
  final expectedAyahs = quranCfg['expected_ayahs'] as int;
  final expectedJuzs = quranCfg['expected_juzs'] as int;
  final expectedHizbs = quranCfg['expected_hizbs'] as int;
  final expectedPages = quranCfg['expected_pages'] as int;
  final expectedSajdas = quranCfg['expected_sajdas'] as int;
  final expectedMushafPages = mushafCfg['expected_pages'] as int;

  if (offline && quranDbFile.existsSync() && mushafDbFile.existsSync()) {
    stdout.writeln(
      'Validating existing assets/data/quran.db & mushaf_layout.db (--offline)...',
    );
    return _verifyBuiltDatabases(
      quranDbFile: quranDbFile,
      mushafDbFile: mushafDbFile,
      expectedSuras: expectedSuras,
      expectedAyahs: expectedAyahs,
      expectedJuzs: expectedJuzs,
      expectedHizbs: expectedHizbs,
      expectedPages: expectedPages,
      expectedSajdas: expectedSajdas,
      expectedMushafPages: expectedMushafPages,
    );
  }

  final client = HttpClient()..connectionTimeout = const Duration(seconds: 25);
  try {
    stdout.writeln('Fetching Tanzil metadata, Quran texts, and Tafsir...');
    final metadataXml = await _fetchCachedText(
      client,
      Uri.parse(quranCfg['metadata_url'] as String),
      File('${cacheDir.path}/quran-data.xml'),
    );
    final uthmaniTxt = await _fetchCachedText(
      client,
      Uri.parse(quranCfg['uthmani_url'] as String),
      File('${cacheDir.path}/tanzil-uthmani.txt'),
    );
    final simpleTxt = await _fetchCachedText(
      client,
      Uri.parse(quranCfg['simple_clean_url'] as String),
      File('${cacheDir.path}/tanzil-simple-clean.txt'),
    );
    final muyassarTxt = await _fetchCachedText(
      client,
      Uri.parse(quranCfg['tafsir_muyassar_url'] as String),
      File('${cacheDir.path}/tanzil-ar-muyassar.txt'),
    );

    stdout.writeln('Fetching AlQuran.cloud cross-check editions...');
    final crossUthmaniJson = await _fetchCachedText(
      client,
      Uri.parse(quranCfg['crosscheck_uthmani_url'] as String),
      File('${cacheDir.path}/alquran-cloud-uthmani.json'),
    );
    final crossMuyassarJson = await _fetchCachedText(
      client,
      Uri.parse(quranCfg['crosscheck_muyassar_url'] as String),
      File('${cacheDir.path}/alquran-cloud-ar-muyassar.json'),
    );

    final meta = _parseTanzilMetadata(metadataXml);
    _assertCount('suras', meta.suras.length, expectedSuras);
    _assertCount('juzs', meta.juzs.length, expectedJuzs);
    _assertCount('hizbs', meta.hizbs.length, expectedHizbs);
    _assertCount('pages', meta.pages.length, expectedPages);
    _assertCount('sajdas', meta.sajdas.length, expectedSajdas);

    final uthmaniMap = _parsePipeText(uthmaniTxt);
    final simpleMap = _parsePipeText(simpleTxt);
    final muyassarMap = _parsePipeText(muyassarTxt);
    _assertCount('tanzil uthmani ayahs', uthmaniMap.length, expectedAyahs);
    _assertCount('tanzil simple ayahs', simpleMap.length, expectedAyahs);
    _assertCount('tanzil muyassar rows', muyassarMap.length, expectedAyahs);

    final crossUthmaniMap = _parseAlQuranCloud(crossUthmaniJson);
    final crossMuyassarMap = _parseAlQuranCloud(crossMuyassarJson);
    _assertCount(
      'alquran.cloud uthmani ayahs',
      crossUthmaniMap.length,
      expectedAyahs,
    );
    _assertCount(
      'alquran.cloud muyassar rows',
      crossMuyassarMap.length,
      expectedAyahs,
    );

    _crossCheckUthmani(uthmaniMap, crossUthmaniMap);
    _crossCheckMuyassar(muyassarMap, crossMuyassarMap);
    stdout.writeln(
      'Cross-check PASSED: 6,236 ayahs + 6,236 Tafsir al-Muyassar entries verified across Tanzil & AlQuran.cloud.',
    );

    _buildQuranSqlite(
      outputFile: quranDbFile,
      meta: meta,
      uthmaniMap: uthmaniMap,
      simpleMap: simpleMap,
      muyassarMap: muyassarMap,
    );
    stdout.writeln(
      'Built assets/data/quran.db (${(quranDbFile.lengthSync() / 1024 / 1024).toStringAsFixed(2)} MB).',
    );

    final pageTemplate = mushafCfg['page_api_template'] as String;
    await _buildMushafLayoutSqlite(
      client: client,
      cacheDir: Directory('${cacheDir.path}/qpc_v2_pages')
        ..createSync(recursive: true),
      outputFile: mushafDbFile,
      pageApiTemplate: pageTemplate,
      totalPages: expectedMushafPages,
    );
    stdout.writeln(
      'Built assets/data/mushaf_layout.db (${(mushafDbFile.lengthSync() / 1024 / 1024).toStringAsFixed(2)} MB).',
    );
  } finally {
    client.close();
  }

  return _verifyBuiltDatabases(
    quranDbFile: quranDbFile,
    mushafDbFile: mushafDbFile,
    expectedSuras: expectedSuras,
    expectedAyahs: expectedAyahs,
    expectedJuzs: expectedJuzs,
    expectedHizbs: expectedHizbs,
    expectedPages: expectedPages,
    expectedSajdas: expectedSajdas,
    expectedMushafPages: expectedMushafPages,
  );
}

class QuranBuildSummary {
  const QuranBuildSummary({
    required this.suras,
    required this.ayahs,
    required this.juzs,
    required this.hizbQuarters,
    required this.pages,
    required this.sajdas,
    required this.tafsirRows,
    required this.mushafPages,
    required this.mushafTokens,
  });

  final int suras;
  final int ayahs;
  final int juzs;
  final int hizbQuarters;
  final int pages;
  final int sajdas;
  final int tafsirRows;
  final int mushafPages;
  final int mushafTokens;
}

class _SuraMeta {
  const _SuraMeta({
    required this.idx,
    required this.ayas,
    required this.start,
    required this.name,
    required this.tname,
    required this.ename,
    required this.type,
    required this.order,
    required this.rukus,
  });
  final int idx, ayas, start, order, rukus;
  final String name, tname, ename, type;
}

class _DivisionMeta {
  const _DivisionMeta({
    required this.idx,
    required this.sura,
    required this.aya,
  });
  final int idx, sura, aya;
  int get key => sura * 1000 + aya;
}

class _SajdaMeta {
  const _SajdaMeta({
    required this.idx,
    required this.sura,
    required this.aya,
    required this.type,
  });
  final int idx, sura, aya;
  final String type;
}

class _QuranMeta {
  const _QuranMeta({
    required this.suras,
    required this.juzs,
    required this.hizbs,
    required this.pages,
    required this.sajdas,
  });
  final List<_SuraMeta> suras;
  final List<_DivisionMeta> juzs;
  final List<_DivisionMeta> hizbs;
  final List<_DivisionMeta> pages;
  final List<_SajdaMeta> sajdas;
}

Future<String> _fetchCachedText(
  HttpClient client,
  Uri uri,
  File cacheFile,
) async {
  if (cacheFile.existsSync() && cacheFile.lengthSync() > 0) {
    return cacheFile.readAsString(encoding: utf8);
  }
  if (uri.scheme != 'https') {
    throw ArgumentError('Only HTTPS sources are allowed: $uri');
  }
  for (var attempt = 1; attempt <= 4; attempt++) {
    try {
      final request = await client.getUrl(uri);
      request.headers.set(HttpHeaders.userAgentHeader, 'NoorAppDataBuilder/1.0');
      final response = await request.close();
      if (response.statusCode == 200) {
        final body = await utf8.decodeStream(response);
        cacheFile.writeAsStringSync(body, encoding: utf8);
        return body;
      }
      await response.drain<void>();
      if (attempt == 4) {
        throw HttpException('HTTP ${response.statusCode} fetching $uri', uri: uri);
      }
    } catch (e) {
      if (attempt == 4) rethrow;
    }
    await Future<void>.delayed(Duration(milliseconds: 400 * attempt));
  }
  throw StateError('Unreachable');
}

String _stripBom(String s) => s.startsWith('\uFEFF') ? s.substring(1) : s;

_QuranMeta _parseTanzilMetadata(String xmlString) {
  final doc = XmlDocument.parse(_stripBom(xmlString));
  final root = doc.rootElement;

  List<_DivisionMeta> parseDivisions(String parentTag, String childTag) {
    final parent = root.findElements(parentTag).first;
    return parent.findElements(childTag).map((e) {
      return _DivisionMeta(
        idx: int.parse(e.getAttribute('index')!),
        sura: int.parse(e.getAttribute('sura')!),
        aya: int.parse(e.getAttribute('aya')!),
      );
    }).toList(growable: false);
  }

  final suras = root.findElements('suras').first.findElements('sura').map((e) {
    return _SuraMeta(
      idx: int.parse(e.getAttribute('index')!),
      ayas: int.parse(e.getAttribute('ayas')!),
      start: int.parse(e.getAttribute('start')!),
      name: e.getAttribute('name')!,
      tname: e.getAttribute('tname')!,
      ename: e.getAttribute('ename')!,
      type: e.getAttribute('type')!,
      order: int.parse(e.getAttribute('order')!),
      rukus: int.parse(e.getAttribute('rukus')!),
    );
  }).toList(growable: false);

  final sajdas = root.findElements('sajdas').first.findElements('sajda').map((e) {
    return _SajdaMeta(
      idx: int.parse(e.getAttribute('index')!),
      sura: int.parse(e.getAttribute('sura')!),
      aya: int.parse(e.getAttribute('aya')!),
      type: e.getAttribute('type')!,
    );
  }).toList(growable: false);

  return _QuranMeta(
    suras: suras,
    juzs: parseDivisions('juzs', 'juz'),
    hizbs: parseDivisions('hizbs', 'quarter'),
    pages: parseDivisions('pages', 'page'),
    sajdas: sajdas,
  );
}

Map<(int, int), String> _parsePipeText(String raw) {
  final result = <(int, int), String>{};
  for (final line in LineSplitter.split(_stripBom(raw))) {
    final trimmed = line.trimRight();
    if (trimmed.isEmpty || trimmed.startsWith('#')) continue;
    final parts = trimmed.split('|');
    if (parts.length < 3) continue;
    final sura = int.parse(parts[0]);
    final aya = int.parse(parts[1]);
    final text = parts.sublist(2).join('|').trim();
    if (text.isEmpty) {
      throw StateError('Empty text for ($sura, $aya)');
    }
    result[(sura, aya)] = text;
  }
  return result;
}

Map<(int, int), String> _parseAlQuranCloud(String jsonText) {
  final root = jsonDecode(_stripBom(jsonText)) as Map<String, dynamic>;
  final data = root['data'] as Map<String, dynamic>;
  final surahs = data['surahs'] as List<dynamic>;
  final result = <(int, int), String>{};
  for (final s in surahs) {
    final suraMap = s as Map<String, dynamic>;
    final suraNum = (suraMap['number'] as num).toInt();
    final ayahs = suraMap['ayahs'] as List<dynamic>;
    for (final a in ayahs) {
      final ayaMap = a as Map<String, dynamic>;
      final ayaNum = (ayaMap['numberInSurah'] as num).toInt();
      result[(suraNum, ayaNum)] = (ayaMap['text'] as String).trim();
    }
  }
  return result;
}

/// Normalizes Arabic text for diacritic-insensitive search and cross-source skeleton checks.
String normalizeArabicSearchText(String input) {
  var s = input.replaceAll(
    RegExp(r'[\u064B-\u065F\u0670\u06D6-\u06ED\u0640]'),
    '',
  );
  s = s
      .replaceAll('أ', 'ا')
      .replaceAll('إ', 'ا')
      .replaceAll('آ', 'ا')
      .replaceAll('ٱ', 'ا')
      .replaceAll('ؤ', 'و')
      .replaceAll('ئ', 'ي')
      .replaceAll('ى', 'ي')
      .replaceAll('ة', 'ه')
      .replaceAll('ـٔ', '')
      .replaceAll('ء', '');
  return s.replaceAll(RegExp(r'\s+'), ' ').trim();
}

String _skeletonForCrossCheck(String input) {
  // Collapse whitespace as well to inspect pure consonantal letter sequences.
  return normalizeArabicSearchText(input).replaceAll(' ', '');
}

void _crossCheckUthmani(
  Map<(int, int), String> tanzil,
  Map<(int, int), String> alQuranCloud,
) {
  // Known benign Tanzil vs KFGQPC-Hafs AlQuran.cloud orthographic dagger-ya encoding variants:
  // (12, 39) & (12, 41): يصحبي vs يصيحبي (small dagger ya encoded as full ya in AlQuran.cloud)
  const knownVariants = <(int, int)>{(12, 39), (12, 41)};

  final mismatches = <String>[];
  for (final entry in tanzil.entries) {
    final key = entry.key;
    final other = alQuranCloud[key];
    if (other == null) {
      mismatches.add('$key missing from AlQuran.cloud');
      continue;
    }
    final s1 = _skeletonForCrossCheck(entry.value);
    final s2 = _skeletonForCrossCheck(other);
    if (s1 != s2 && !knownVariants.contains(key)) {
      mismatches.add('$key: "$s1" != "$s2"');
    }
  }
  if (mismatches.isNotEmpty) {
    throw StateError(
      'Uthmani cross-check failed with ${mismatches.length} mismatch(es): '
      '${mismatches.take(5).join(' | ')}',
    );
  }
}

void _crossCheckMuyassar(
  Map<(int, int), String> tanzil,
  Map<(int, int), String> alQuranCloud,
) {
  final mismatches = <String>[];
  for (final entry in tanzil.entries) {
    final other = alQuranCloud[entry.key];
    if (other == null) {
      mismatches.add('${entry.key} missing from AlQuran.cloud muyassar');
      continue;
    }
    final s1 = _skeletonForCrossCheck(entry.value);
    final s2 = _skeletonForCrossCheck(other);
    if (s1 != s2) {
      mismatches.add('${entry.key}: muyassar mismatch');
    }
  }
  if (mismatches.isNotEmpty) {
    throw StateError(
      'Muyassar cross-check failed with ${mismatches.length} mismatch(es): '
      '${mismatches.take(5).join(' | ')}',
    );
  }
}

int _findDivisionIndex(List<_DivisionMeta> divisions, int sura, int aya) {
  final target = sura * 1000 + aya;
  var low = 0;
  var high = divisions.length - 1;
  var ans = divisions.first.idx;
  while (low <= high) {
    final mid = (low + high) >> 1;
    if (divisions[mid].key <= target) {
      ans = divisions[mid].idx;
      low = mid + 1;
    } else {
      high = mid - 1;
    }
  }
  return ans;
}

void _buildQuranSqlite({
  required File outputFile,
  required _QuranMeta meta,
  required Map<(int, int), String> uthmaniMap,
  required Map<(int, int), String> simpleMap,
  required Map<(int, int), String> muyassarMap,
}) {
  if (outputFile.existsSync()) outputFile.deleteSync();
  final db = sqlite3.open(outputFile.path);
  try {
    db.execute('''
      PRAGMA journal_mode = OFF;
      PRAGMA synchronous = OFF;
      CREATE TABLE sura (
        idx INTEGER PRIMARY KEY,
        ayas INTEGER NOT NULL,
        start INTEGER NOT NULL,
        name TEXT NOT NULL,
        tname TEXT NOT NULL,
        ename TEXT NOT NULL,
        type TEXT NOT NULL,
        revel_order INTEGER NOT NULL,
        rukus INTEGER NOT NULL
      );
      CREATE TABLE juz (
        idx INTEGER PRIMARY KEY,
        sura INTEGER NOT NULL,
        aya INTEGER NOT NULL
      );
      CREATE TABLE hizb (
        idx INTEGER PRIMARY KEY,
        sura INTEGER NOT NULL,
        aya INTEGER NOT NULL
      );
      CREATE TABLE page (
        idx INTEGER PRIMARY KEY,
        sura INTEGER NOT NULL,
        aya INTEGER NOT NULL
      );
      CREATE TABLE sajda (
        idx INTEGER PRIMARY KEY,
        sura INTEGER NOT NULL,
        aya INTEGER NOT NULL,
        type TEXT NOT NULL
      );
      CREATE TABLE ayah (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        sura INTEGER NOT NULL,
        aya INTEGER NOT NULL,
        page INTEGER NOT NULL,
        juz INTEGER NOT NULL,
        hizb INTEGER NOT NULL,
        sajda INTEGER NOT NULL DEFAULT 0,
        text_uthmani TEXT NOT NULL,
        text_simple TEXT NOT NULL,
        UNIQUE(sura, aya)
      );
      CREATE VIRTUAL TABLE ayah_fts USING fts5(
        sura UNINDEXED,
        aya UNINDEXED,
        page UNINDEXED,
        text_simple,
        content='ayah',
        content_rowid='id',
        tokenize='unicode61'
      );
      CREATE TABLE tafsir (
        sura INTEGER NOT NULL,
        aya INTEGER NOT NULL,
        text TEXT NOT NULL,
        PRIMARY KEY(sura, aya)
      );
    ''');

    final sajdaKeys = <(int, int), int>{
      for (final s in meta.sajdas) (s.sura, s.aya): s.idx,
    };

    db.execute('BEGIN');
    final insSura = db.prepare(
      'INSERT INTO sura (idx, ayas, start, name, tname, ename, type, revel_order, rukus) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)',
    );
    for (final s in meta.suras) {
      insSura.execute([
        s.idx,
        s.ayas,
        s.start,
        s.name,
        s.tname,
        s.ename,
        s.type,
        s.order,
        s.rukus,
      ]);
    }
    insSura.close();

    final insJuz = db.prepare('INSERT INTO juz (idx, sura, aya) VALUES (?, ?, ?)');
    for (final j in meta.juzs) {
      insJuz.execute([j.idx, j.sura, j.aya]);
    }
    insJuz.close();

    final insHizb = db.prepare('INSERT INTO hizb (idx, sura, aya) VALUES (?, ?, ?)');
    for (final h in meta.hizbs) {
      insHizb.execute([h.idx, h.sura, h.aya]);
    }
    insHizb.close();

    final insPage = db.prepare('INSERT INTO page (idx, sura, aya) VALUES (?, ?, ?)');
    for (final p in meta.pages) {
      insPage.execute([p.idx, p.sura, p.aya]);
    }
    insPage.close();

    final insSajda = db.prepare(
      'INSERT INTO sajda (idx, sura, aya, type) VALUES (?, ?, ?, ?)',
    );
    for (final s in meta.sajdas) {
      insSajda.execute([s.idx, s.sura, s.aya, s.type]);
    }
    insSajda.close();

    final insAyah = db.prepare(
      'INSERT INTO ayah (sura, aya, page, juz, hizb, sajda, text_uthmani, text_simple) VALUES (?, ?, ?, ?, ?, ?, ?, ?)',
    );
    final insTafsir = db.prepare(
      'INSERT INTO tafsir (sura, aya, text) VALUES (?, ?, ?)',
    );

    for (final sura in meta.suras) {
      for (var ayaNum = 1; ayaNum <= sura.ayas; ayaNum++) {
        final key = (sura.idx, ayaNum);
        final uthmani = uthmaniMap[key];
        final simpleRaw = simpleMap[key];
        final tafsir = muyassarMap[key];
        if (uthmani == null || simpleRaw == null || tafsir == null) {
          throw StateError('Missing ayah/tafsir data for $key');
        }
        final pageNum = _findDivisionIndex(meta.pages, sura.idx, ayaNum);
        final juzNum = _findDivisionIndex(meta.juzs, sura.idx, ayaNum);
        final hizbQuarter = _findDivisionIndex(meta.hizbs, sura.idx, ayaNum);
        final sajdaIdx = sajdaKeys[key] ?? 0;
        final normalizedSearch = normalizeArabicSearchText(simpleRaw);

        insAyah.execute([
          sura.idx,
          ayaNum,
          pageNum,
          juzNum,
          hizbQuarter,
          sajdaIdx,
          uthmani,
          normalizedSearch,
        ]);
        insTafsir.execute([sura.idx, ayaNum, tafsir]);
      }
    }
    insAyah.close();
    insTafsir.close();

    db.execute('''
      INSERT INTO ayah_fts(ayah_fts) VALUES('rebuild');
      CREATE INDEX idx_ayah_page ON ayah(page, sura, aya);
      CREATE INDEX idx_ayah_juz ON ayah(juz, sura, aya);
      CREATE INDEX idx_ayah_hizb ON ayah(hizb, sura, aya);
      CREATE INDEX idx_ayah_sura ON ayah(sura, aya);
    ''');
    db.execute('COMMIT');
    db.execute('VACUUM;');
  } finally {
    db.close();
  }
}

Future<void> _buildMushafLayoutSqlite({
  required HttpClient client,
  required Directory cacheDir,
  required File outputFile,
  required String pageApiTemplate,
  required int totalPages,
}) async {
  stdout.writeln(
    'Fetching QPC V2 604-page Mushaf layout (cached under ${cacheDir.path})...',
  );

  // Fetch 6 pages at a time to stay polite & reliable.
  const batchSize = 6;
  final pagePayloads = List<List<Map<String, dynamic>>?>.filled(totalPages + 1, null);

  for (var start = 1; start <= totalPages; start += batchSize) {
    final end = (start + batchSize - 1).clamp(1, totalPages);
    final futures = <Future<void>>[];
    for (var p = start; p <= end; p++) {
      final pageNum = p;
      futures.add(() async {
        final cacheFile = File('${cacheDir.path}/page_$pageNum.json');
        String rawJson;
        if (cacheFile.existsSync() && cacheFile.lengthSync() > 0) {
          rawJson = cacheFile.readAsStringSync(encoding: utf8);
        } else {
          final allVerses = <dynamic>[];
          int? nextPage = 1;
          while (nextPage != null) {
            final baseUrl = pageApiTemplate.replaceAll('{page}', '$pageNum');
            final uri = Uri.parse(
              nextPage == 1 ? baseUrl : '$baseUrl&page=$nextPage',
            );
            final pageBody = await _fetchWithRetry(client, uri);
            final decoded = jsonDecode(pageBody) as Map<String, dynamic>;
            allVerses.addAll(decoded['verses'] as List<dynamic>);
            final pagination = decoded['pagination'] as Map<String, dynamic>?;
            nextPage = (pagination?['next_page'] as num?)?.toInt();
          }
          rawJson = jsonEncode({'verses': allVerses});
          cacheFile.writeAsStringSync(rawJson, encoding: utf8);
        }
        final decoded = jsonDecode(rawJson) as Map<String, dynamic>;
        pagePayloads[pageNum] = (decoded['verses'] as List<dynamic>)
            .cast<Map<String, dynamic>>();
      }());
    }
    await Future.wait(futures);
    if (end % 120 == 0 || end == totalPages) {
      stdout.writeln('  Mushaf pages loaded: $end / $totalPages');
    }
  }

  // Bucket all words by their authoritative QPC V2 `word.page_number` so every
  // token matches its exact per-page `p{page}.ttf` glyph font (fixing V1/V2 boundaries
  // such as 80:41-42 on p586) while remaining monotonically ordered by sura/aya/position.
  final seenWordIds = <int>{};
  final bucketedTokens = List<List<Map<String, dynamic>>>.generate(
    totalPages + 1,
    (_) => <Map<String, dynamic>>[],
  );
  for (var reqPage = 1; reqPage <= totalPages; reqPage++) {
    final verses = pagePayloads[reqPage];
    if (verses == null || verses.isEmpty) {
      throw StateError('No verses found in payload for page $reqPage');
    }
    for (final v in verses) {
      final keyParts = (v['verse_key'] as String).split(':');
      final sura = int.parse(keyParts[0]);
      final aya = int.parse(keyParts[1]);
      final words = v['words'] as List<dynamic>;
      for (final w in words) {
        final wordMap = w as Map<String, dynamic>;
        final wid = (wordMap['id'] as num?)?.toInt();
        if (wid != null && !seenWordIds.add(wid)) continue;
        final targetPage =
            ((wordMap['page_number'] as num?)?.toInt() ?? reqPage).clamp(
          1,
          totalPages,
        );
        bucketedTokens[targetPage].add({
          'sura': sura,
          'aya': aya,
          'position': (wordMap['position'] as num?)?.toInt() ?? 0,
          'line_number': (wordMap['line_number'] as num?)?.toInt() ?? 0,
          'char_type': wordMap['char_type_name'] as String? ?? 'word',
          'code_v2': wordMap['code_v2'] as String? ?? '',
          'text_uthmani': wordMap['text_uthmani'] as String? ?? '',
        });
      }
    }
  }

  if (outputFile.existsSync()) outputFile.deleteSync();
  final db = sqlite3.open(outputFile.path);
  try {
    db.execute('''
      PRAGMA journal_mode = OFF;
      PRAGMA synchronous = OFF;
      CREATE TABLE mushaf_page (
        page_number INTEGER PRIMARY KEY,
        min_sura INTEGER NOT NULL,
        max_sura INTEGER NOT NULL,
        word_count INTEGER NOT NULL
      );
      CREATE TABLE mushaf_token (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        page_number INTEGER NOT NULL,
        line_number INTEGER NOT NULL,
        sura INTEGER NOT NULL,
        aya INTEGER NOT NULL,
        position INTEGER NOT NULL,
        char_type TEXT NOT NULL,
        code_v2 TEXT NOT NULL,
        text_uthmani TEXT NOT NULL
      );
    ''');

    db.execute('BEGIN');
    final insPage = db.prepare(
      'INSERT INTO mushaf_page (page_number, min_sura, max_sura, word_count) VALUES (?, ?, ?, ?)',
    );
    final insToken = db.prepare(
      'INSERT INTO mushaf_token (page_number, line_number, sura, aya, position, char_type, code_v2, text_uthmani) VALUES (?, ?, ?, ?, ?, ?, ?, ?)',
    );

    for (var pageNum = 1; pageNum <= totalPages; pageNum++) {
      final tokens = bucketedTokens[pageNum];
      if (tokens.isEmpty) {
        throw StateError('No QPC V2 tokens found for Mushaf page $pageNum');
      }
      tokens.sort((a, b) {
        final sCmp = (a['sura'] as int).compareTo(b['sura'] as int);
        if (sCmp != 0) return sCmp;
        final aCmp = (a['aya'] as int).compareTo(b['aya'] as int);
        if (aCmp != 0) return aCmp;
        return (a['position'] as int).compareTo(b['position'] as int);
      });

      var minSura = 999;
      var maxSura = 0;
      var prevLine = 1;

      for (final t in tokens) {
        final sura = t['sura'] as int;
        final aya = t['aya'] as int;
        final position = t['position'] as int;
        final rawLine = t['line_number'] as int;
        final charType = t['char_type'] as String;
        final codeV2 = t['code_v2'] as String;
        final textUthmani = t['text_uthmani'] as String;

        if (rawLine < 1 || rawLine > 15 || codeV2.isEmpty) {
          throw StateError(
            'Invalid token on page $pageNum ($sura:$aya pos $position): line=$rawLine code="$codeV2"',
          );
        }
        // Keep reading-order line_number monotonic (handles rare upstream ayah-end tag slip e.g. 84:21).
        final lineNumber = rawLine < prevLine ? prevLine : rawLine;
        prevLine = lineNumber;

        if (sura < minSura) minSura = sura;
        if (sura > maxSura) maxSura = sura;

        insToken.execute([
          pageNum,
          lineNumber,
          sura,
          aya,
          position,
          charType,
          codeV2,
          textUthmani,
        ]);
      }
      insPage.execute([pageNum, minSura, maxSura, tokens.length]);
    }

    insPage.close();
    insToken.close();
    db.execute('CREATE INDEX idx_mushaf_page_line ON mushaf_token(page_number, line_number, id);');
    db.execute('COMMIT');
    db.execute('VACUUM;');
  } finally {
    db.close();
  }
}

Future<String> _fetchWithRetry(HttpClient client, Uri uri) async {
  for (var attempt = 1; attempt <= 5; attempt++) {
    try {
      final request = await client.getUrl(uri);
      request.headers.set(HttpHeaders.userAgentHeader, 'NoorAppDataBuilder/1.0');
      final response = await request.close();
      if (response.statusCode == 200) {
        return await utf8.decodeStream(response);
      }
      await response.drain<void>();
      if (attempt == 5) {
        throw HttpException('HTTP ${response.statusCode} fetching $uri', uri: uri);
      }
    } catch (_) {
      if (attempt == 5) rethrow;
    }
    await Future<void>.delayed(Duration(milliseconds: 500 * attempt));
  }
  throw StateError('Unreachable');
}

QuranBuildSummary _verifyBuiltDatabases({
  required File quranDbFile,
  required File mushafDbFile,
  required int expectedSuras,
  required int expectedAyahs,
  required int expectedJuzs,
  required int expectedHizbs,
  required int expectedPages,
  required int expectedSajdas,
  required int expectedMushafPages,
}) {
  final qdb = sqlite3.open(quranDbFile.path, mode: OpenMode.readOnly);
  final mdb = sqlite3.open(mushafDbFile.path, mode: OpenMode.readOnly);
  try {
    int countTable(Database db, String table) =>
        (db.select('SELECT COUNT(*) AS c FROM $table').first['c'] as int);

    final suras = countTable(qdb, 'sura');
    final ayahs = countTable(qdb, 'ayah');
    final juzs = countTable(qdb, 'juz');
    final hizbs = countTable(qdb, 'hizb');
    final pages = countTable(qdb, 'page');
    final sajdas = countTable(qdb, 'sajda');
    final tafsirRows = countTable(qdb, 'tafsir');

    _assertCount('sura', suras, expectedSuras);
    _assertCount('ayah', ayahs, expectedAyahs);
    _assertCount('juz', juzs, expectedJuzs);
    _assertCount('hizb', hizbs, expectedHizbs);
    _assertCount('page', pages, expectedPages);
    _assertCount('sajda', sajdas, expectedSajdas);
    _assertCount('tafsir', tafsirRows, expectedAyahs);

    final baqarahCount =
        qdb.select('SELECT COUNT(*) AS c FROM ayah WHERE sura = 2').first['c'] as int;
    _assertCount('Al-Baqarah ayahs', baqarahCount, 286);

    final ftsHit = qdb.select(
      "SELECT sura, aya FROM ayah_fts WHERE ayah_fts MATCH 'الصمد'",
    );
    if (ftsHit.isEmpty ||
        !ftsHit.any((r) => r['sura'] == 112 && r['aya'] == 2)) {
      throw StateError('FTS5 verification failed for query الصمد');
    }

    final mushafPages = countTable(mdb, 'mushaf_page');
    final mushafTokens = countTable(mdb, 'mushaf_token');
    _assertCount('mushaf_page', mushafPages, expectedMushafPages);
    if (mushafTokens < 80000) {
      throw StateError('Unexpectedly low mushaf_token count: $mushafTokens');
    }

    return QuranBuildSummary(
      suras: suras,
      ayahs: ayahs,
      juzs: juzs,
      hizbQuarters: hizbs,
      pages: pages,
      sajdas: sajdas,
      tafsirRows: tafsirRows,
      mushafPages: mushafPages,
      mushafTokens: mushafTokens,
    );
  } finally {
    qdb.close();
    mdb.close();
  }
}

void _assertCount(String label, int actual, int expected) {
  if (actual != expected) {
    throw StateError('Integrity check failed for $label: $actual != $expected');
  }
}
