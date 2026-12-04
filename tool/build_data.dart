import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:yaml/yaml.dart';

import 'quran_data_builder.dart';

/// Build-time data verification & manifest generator for Noor (نور).
///
/// Usage:
///   dart run tool/build_data.dart               # downloads from HTTPS, validates, writes assets + MANIFEST.json
///   dart run tool/build_data.dart --offline     # validates existing local assets & refreshes MANIFEST.json
///   dart run tool/build_data.dart --verify-only # strictly verifies local assets against committed MANIFEST.json without modifying it
Future<void> main(List<String> args) async {
  final verifyOnly = args.contains('--verify-only');
  final offline = verifyOnly || args.contains('--offline');
  final root = Directory.current;
  final sourcesFile = File('${root.path}/tool/sources.yaml');
  if (!sourcesFile.existsSync()) {
    stderr.writeln('ERROR: tool/sources.yaml not found.');
    exitCode = 2;
    return;
  }

  final sourcesYaml = loadYaml(sourcesFile.readAsStringSync()) as YamlMap;
  final azkarCfg = sourcesYaml['azkar'] as YamlMap;
  final azkarUrl = Uri.parse(azkarCfg['url'] as String);
  final minCategories = azkarCfg['min_categories'] as int;
  final minItems = azkarCfg['min_items'] as int;

  final dataDir = Directory('${root.path}/assets/data')
    ..createSync(recursive: true);
  final azkarOutput = File('${dataDir.path}/azkar.json');

  if (!offline || !azkarOutput.existsSync()) {
    stdout.writeln('Fetching verified Hisn al-Muslim dataset from $azkarUrl...');
    final rawJsonText = await _fetchHttpsText(azkarUrl);
    final rawMap = jsonDecode(_stripBom(rawJsonText)) as Map<String, dynamic>;

    final built = _transformAndValidateHisn(
      rawMap: rawMap,
      minCategories: minCategories,
      minItems: minItems,
      sourceName: azkarCfg['source_name'] as String,
      license: azkarCfg['license'] as String,
    );

    const encoder = JsonEncoder.withIndent('  ');
    azkarOutput.writeAsStringSync('${encoder.convert(built)}\n', encoding: utf8);
    stdout.writeln(
      'Wrote verified assets/data/azkar.json '
      '(${built['categoryCount']} categories, ${built['itemCount']} items).',
    );
  } else {
    stdout.writeln('Validating existing assets/data/azkar.json (--offline)...');
    final parsed =
        jsonDecode(azkarOutput.readAsStringSync(encoding: utf8)) as Map<String, dynamic>;
    _validateBuiltAzkar(
      parsed,
      minCategories: minCategories,
      minItems: minItems,
    );
  }

  // Validate cities.json
  final citiesCfg = sourcesYaml['cities'] as YamlMap;
  final minCities = citiesCfg['min_cities'] as int;
  final citiesFile = File('${dataDir.path}/cities.json');
  if (!citiesFile.existsSync()) {
    stderr.writeln('ERROR: assets/data/cities.json missing.');
    exitCode = 2;
    return;
  }
  final cities = jsonDecode(citiesFile.readAsStringSync(encoding: utf8)) as List<dynamic>;
  if (cities.length < minCities) {
    stderr.writeln(
      'ERROR: cities.json has ${cities.length} cities (expected >= $minCities).',
    );
    exitCode = 2;
    return;
  }
  for (final c in cities) {
    final map = c as Map<String, dynamic>;
    final lat = (map['lat'] as num).toDouble();
    final lng = (map['lng'] as num).toDouble();
    if ((map['name'] as String).trim().isEmpty ||
        lat < -90 ||
        lat > 90 ||
        lng < -180 ||
        lng > 180) {
      stderr.writeln('ERROR: Invalid city entry in cities.json: $map');
      exitCode = 2;
      return;
    }
  }

  // Build & validate 99 Names of Allah (Asma Allah al-Husna)
  final namesCfg = sourcesYaml['names_of_allah'] as YamlMap;
  final namesUrl = Uri.parse(namesCfg['url'] as String);
  final expectedNamesCount = namesCfg['expected_count'] as int;
  final namesOutput = File('${dataDir.path}/names_of_allah.json');

  if (!offline || !namesOutput.existsSync()) {
    stdout.writeln('Fetching verified 99 Names of Allah dataset from $namesUrl...');
    final rawNamesText = await _fetchHttpsText(namesUrl);
    final rawList = jsonDecode(_stripBom(rawNamesText)) as List<dynamic>;
    final builtNames = _transformAndValidateNamesOfAllah(
      rawList: rawList,
      expectedCount: expectedNamesCount,
      sourceName: namesCfg['source_name'] as String,
      license: namesCfg['license'] as String,
    );
    const encoder = JsonEncoder.withIndent('  ');
    namesOutput.writeAsStringSync('${encoder.convert(builtNames)}\n', encoding: utf8);
    stdout.writeln(
      'Wrote verified assets/data/names_of_allah.json (${builtNames['count']} names).',
    );
  } else {
    stdout.writeln('Validating existing assets/data/names_of_allah.json (--offline)...');
    final parsedNames =
        jsonDecode(namesOutput.readAsStringSync(encoding: utf8)) as Map<String, dynamic>;
    _validateBuiltNamesOfAllah(parsedNames, expectedCount: expectedNamesCount);
  }

  // Build & cross-check Quran + Tafsir + 604-page Mushaf layout SQLite DBs
  final quranSummary = await buildAndVerifyQuranAssets(
    root: root,
    sourcesYaml: sourcesYaml,
    offline: offline,
  );

  // Generate SHA-256 MANIFEST.json across all bundled assets
  final assetPaths = <String>[
    'assets/data/azkar.json',
    'assets/data/cities.json',
    'assets/data/ayah_reciters.json',
    'assets/data/names_of_allah.json',
    'assets/data/quran.db',
    'assets/data/mushaf_layout.db',
    'assets/fonts/NotoSansArabic-Regular.ttf',
    'assets/fonts/NotoSansArabic-Bold.ttf',
    'assets/fonts/Amiri-Regular.ttf',
    'assets/fonts/Amiri-Bold.ttf',
    'assets/fonts/UthmanicHafs.ttf',
    'assets/fonts/SurahNames.ttf',
  ];

  final entries = <String, Map<String, dynamic>>{};
  for (final relPath in assetPaths) {
    final file = File('${root.path}/$relPath');
    if (!file.existsSync()) {
      stderr.writeln('ERROR: Required asset missing: $relPath');
      exitCode = 2;
      return;
    }
    final bytes = file.readAsBytesSync();
    final hash = sha256.convert(bytes).toString();
    entries[relPath] = {
      'sha256': hash,
      'bytes': bytes.length,
    };
  }

  final azkarParsed =
      jsonDecode(azkarOutput.readAsStringSync(encoding: utf8)) as Map<String, dynamic>;
  final namesParsed =
      jsonDecode(namesOutput.readAsStringSync(encoding: utf8)) as Map<String, dynamic>;
  final manifest = {
    'schemaVersion': 2,
    'counts': {
      'azkarCategories': azkarParsed['categoryCount'],
      'azkarItems': azkarParsed['itemCount'],
      'cities': cities.length,
      'namesOfAllah': namesParsed['count'],
      'suras': quranSummary.suras,
      'ayahs': quranSummary.ayahs,
      'juzs': quranSummary.juzs,
      'hizbQuarters': quranSummary.hizbQuarters,
      'pages': quranSummary.pages,
      'sajdas': quranSummary.sajdas,
      'tafsirRows': quranSummary.tafsirRows,
      'mushafPages': quranSummary.mushafPages,
      'mushafTokens': quranSummary.mushafTokens,
    },
    'files': entries,
  };

  final manifestFile = File('${dataDir.path}/MANIFEST.json');
  if (verifyOnly) {
    if (!manifestFile.existsSync()) {
      stderr.writeln('ERROR: assets/data/MANIFEST.json missing.');
      exitCode = 2;
      return;
    }
    final committed =
        jsonDecode(manifestFile.readAsStringSync(encoding: utf8))
            as Map<String, dynamic>;
    final committedFiles =
        committed['files'] as Map<String, dynamic>? ?? const {};
    var mismatches = 0;
    if (committedFiles.length != entries.length) {
      stderr.writeln(
        'ERROR: MANIFEST.json tracks ${committedFiles.length} files, expected ${entries.length}.',
      );
      mismatches++;
    }
    for (final entry in entries.entries) {
      final expected = committedFiles[entry.key] as Map<String, dynamic>?;
      if (expected == null) {
        stderr.writeln('ERROR: Missing in MANIFEST.json: ${entry.key}');
        mismatches++;
        continue;
      }
      if (expected['sha256'] != entry.value['sha256'] ||
          expected['bytes'] != entry.value['bytes']) {
        stderr.writeln('ERROR: Integrity mismatch for ${entry.key}');
        mismatches++;
      }
    }
    if (mismatches > 0) {
      exitCode = 1;
      return;
    }
    stdout.writeln(
      'Verified assets/data/MANIFEST.json (${entries.length} assets match SHA-256 & byte lengths).',
    );
    return;
  }

  const encoder = JsonEncoder.withIndent('  ');
  manifestFile.writeAsStringSync('${encoder.convert(manifest)}\n', encoding: utf8);
  stdout.writeln(
    'Wrote assets/data/MANIFEST.json (${entries.length} assets SHA-256 locked).',
  );
}

Future<String> _fetchHttpsText(Uri uri) async {
  if (uri.scheme != 'https') {
    throw ArgumentError('Only HTTPS sources are allowed: $uri');
  }
  final client = HttpClient()..connectionTimeout = const Duration(seconds: 20);
  try {
    final request = await client.getUrl(uri);
    request.headers.set(HttpHeaders.userAgentHeader, 'NoorAppDataBuilder/1.0');
    final response = await request.close();
    if (response.statusCode != 200) {
      throw HttpException(
        'HTTP ${response.statusCode} fetching $uri',
        uri: uri,
      );
    }
    return await utf8.decodeStream(response);
  } finally {
    client.close();
  }
}

String _stripBom(String input) {
  return input.startsWith('\uFEFF') ? input.substring(1) : input;
}

/// Strips Arabic tashkeel/diacritics & tatweel for diacritic-insensitive search,
/// without ever mutating the original displayed religious text.
String stripArabicDiacritics(String input) {
  var s = input.replaceAll(RegExp(r'[\u064B-\u065F\u0670\u0640]'), '');
  s = s
      .replaceAll('أ', 'ا')
      .replaceAll('إ', 'ا')
      .replaceAll('آ', 'ا')
      .replaceAll('ٱ', 'ا')
      .replaceAll('ى', 'ي')
      .replaceAll('ة', 'ه');
  return s.replaceAll(RegExp(r'\s+'), ' ').trim();
}

Map<String, dynamic> _transformAndValidateHisn({
  required Map<String, dynamic> rawMap,
  required int minCategories,
  required int minItems,
  required String sourceName,
  required String license,
}) {
  final categories = <Map<String, dynamic>>[];
  var catIndex = 0;
  var totalItems = 0;

  for (final entry in rawMap.entries) {
    catIndex++;
    final rawTitle = entry.key.replaceAll('\r\n', '\n').trim();
    if (rawTitle.isEmpty) {
      throw StateError('Empty category title at index $catIndex');
    }
    final obj = entry.value as Map<String, dynamic>;
    final rawItems = obj['Adhkar'] as List<dynamic>? ?? const [];
    final items = <Map<String, dynamic>>[];

    for (var i = 0; i < rawItems.length; i++) {
      final rawItem = rawItems[i] as Map<String, dynamic>;
      final text = (rawItem['Text'] as String? ?? '')
          .replaceAll('\r\n', '\n')
          .trim();
      final count = (rawItem['Count'] as num?)?.toInt() ?? 0;
      final reference = (rawItem['Reference'] as String? ?? '')
          .replaceAll('\r\n', '\n')
          .trim();

      if (text.isEmpty) {
        throw StateError('Empty zikr text in "$rawTitle" item ${i + 1}');
      }
      if (count < 1) {
        throw StateError('Invalid zikr count ($count) in "$rawTitle" item ${i + 1}');
      }
      if (reference.isEmpty) {
        throw StateError('Missing zikr reference in "$rawTitle" item ${i + 1}');
      }

      totalItems++;
      items.add({
        'id': 'cat_${catIndex}_item_${i + 1}',
        'text': text,
        'searchText': stripArabicDiacritics(text),
        'count': count,
        'reference': reference,
      });
    }

    if (items.isEmpty) {
      throw StateError('Category "$rawTitle" has 0 items');
    }

    final plainTitle = stripArabicDiacritics(rawTitle);
    categories.add({
      'id': 'cat_$catIndex',
      'chapterNumber': catIndex,
      'title': rawTitle,
      'searchTitle': plainTitle,
      'featuredRank': _featuredRankFor(plainTitle),
      'items': items,
    });
  }

  final built = {
    'source': sourceName,
    'license': license,
    'categoryCount': categories.length,
    'itemCount': totalItems,
    'categories': categories,
  };

  _validateBuiltAzkar(
    built,
    minCategories: minCategories,
    minItems: minItems,
  );
  return built;
}

int _featuredRankFor(String plainTitle) {
  if (plainTitle.contains('اذكار الصباح')) return 1;
  if (plainTitle.contains('اذكار المساء')) return 2;
  if (plainTitle.contains('اذكار النوم')) return 3;
  if (plainTitle.contains('الاستيقاظ من النوم')) return 4;
  if (plainTitle.contains('بعد السلام من الصلاه')) return 5;
  if (plainTitle.contains('الوضوء')) return 6;
  if (plainTitle.contains('المسجد')) return 7;
  if (plainTitle.contains('المنزل')) return 8;
  if (plainTitle.contains('الطعام')) return 9;
  if (plainTitle.contains('السفر')) return 10;
  if (plainTitle.contains('الكرب') || plainTitle.contains('الهم والحزن')) return 11;
  return 999;
}

void _validateBuiltAzkar(
  Map<String, dynamic> built, {
  required int minCategories,
  required int minItems,
}) {
  final categories = built['categories'] as List<dynamic>? ?? const [];
  if (categories.length < minCategories) {
    throw StateError(
      'Expected at least $minCategories categories, found ${categories.length}',
    );
  }
  var countItems = 0;
  for (final c in categories) {
    final cat = c as Map<String, dynamic>;
    final items = cat['items'] as List<dynamic>? ?? const [];
    if ((cat['title'] as String? ?? '').trim().isEmpty || items.isEmpty) {
      throw StateError('Invalid category entry: ${cat['id']}');
    }
    for (final it in items) {
      final item = it as Map<String, dynamic>;
      final text = (item['text'] as String? ?? '').trim();
      final count = (item['count'] as num?)?.toInt() ?? 0;
      final reference = (item['reference'] as String? ?? '').trim();
      if (text.isEmpty || count < 1 || reference.isEmpty) {
        throw StateError('Integrity check failed for item ${item['id']}');
      }
      countItems++;
    }
  }
  if (countItems < minItems) {
    throw StateError(
      'Expected at least $minItems total azkar items, found $countItems',
    );
  }
}

Map<String, dynamic> _transformAndValidateNamesOfAllah({
  required List<dynamic> rawList,
  required int expectedCount,
  required String sourceName,
  required String license,
}) {
  final items = <Map<String, dynamic>>[];
  for (var i = 0; i < rawList.length; i++) {
    final row = rawList[i] as Map<String, dynamic>;
    final id = (row['id'] as num?)?.toInt() ?? (i + 1);
    final name = (row['name'] as String? ?? '').trim();
    final nameArabic = (row['name_arabic'] as String? ?? name).trim();
    final meaning = (row['meaning'] as String? ?? '').replaceAll('\r\n', '\n').trim();
    final explanation = (row['explanation'] as String? ?? '')
        .replaceAll('\r\n', '\n')
        .trim();

    final quranEvidence = <Map<String, String>>[];
    for (final rawEv in (row['quran_evidence'] as List<dynamic>? ?? const [])) {
      if (rawEv is Map<String, dynamic>) {
        final text = (rawEv['text'] as String? ?? '').trim();
        final src = (rawEv['source'] as String? ?? '').trim();
        if (text.isNotEmpty) {
          quranEvidence.add({'text': text, 'source': src});
        }
      }
    }

    final hadithEvidence = <Map<String, String>>[];
    for (final rawEv in (row['hadith_evidence'] as List<dynamic>? ?? const [])) {
      if (rawEv is Map<String, dynamic>) {
        final text = (rawEv['text'] as String? ?? '').trim();
        final src = (rawEv['source'] as String? ?? '').trim();
        if (text.isNotEmpty) {
          hadithEvidence.add({'text': text, 'source': src});
        }
      }
    }

    final bookRef = row['book_reference'] as Map<String, dynamic>?;
    final chapter = (bookRef?['chapter'] as String? ?? '').trim();
    final page = (bookRef?['page'] as num?)?.toInt();

    items.add({
      'id': id,
      'name': name,
      'nameArabic': nameArabic,
      'meaning': meaning,
      'explanation': explanation,
      'searchText': stripArabicDiacritics('$nameArabic $name $meaning'),
      'quranEvidence': quranEvidence,
      'hadithEvidence': hadithEvidence,
      if (chapter.isNotEmpty) 'bookChapter': chapter,
      'bookPage': ?page,
    });
  }

  final built = {
    'source': sourceName,
    'license': license,
    'count': items.length,
    'names': items,
  };
  _validateBuiltNamesOfAllah(built, expectedCount: expectedCount);
  return built;
}

void _validateBuiltNamesOfAllah(
  Map<String, dynamic> built, {
  required int expectedCount,
}) {
  final names = built['names'] as List<dynamic>? ?? const [];
  if (names.length != expectedCount) {
    throw StateError(
      'Expected exactly $expectedCount Names of Allah, found ${names.length}',
    );
  }
  final seenIds = <int>{};
  for (final n in names) {
    final m = n as Map<String, dynamic>;
    final id = (m['id'] as num?)?.toInt() ?? 0;
    final nameArabic = (m['nameArabic'] as String? ?? '').trim();
    final meaning = (m['meaning'] as String? ?? '').trim();
    if (id < 1 || !seenIds.add(id)) {
      throw StateError('Invalid or duplicate Name of Allah id: $id');
    }
    if (nameArabic.isEmpty || meaning.isEmpty) {
      throw StateError('Empty nameArabic or meaning for Name of Allah id: $id');
    }
  }
}
