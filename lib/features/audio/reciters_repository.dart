import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import 'audio_models.dart';

/// Loads curated offline `everyayah.com` reciters and caches the live
/// `mp3quran.net/api/v3/reciters?language=ar` catalog for offline browsing.
class RecitersRepository {
  RecitersRepository({
    http.Client? httpClient,
    this.overrideAyahRecitersPath,
  }) : _providedClient = httpClient;

  static const _mp3QuranUrl =
      'https://www.mp3quran.net/api/v3/reciters?language=ar';

  final http.Client? _providedClient;
  http.Client? _ownedClient;
  final String? overrideAyahRecitersPath;

  List<AyahReciter>? _ayahCache;
  List<Mp3QuranReciter>? _mp3QuranCache;

  http.Client get _client => _providedClient ?? (_ownedClient ??= http.Client());

  Future<List<AyahReciter>> getAyahReciters() async {
    if (_ayahCache != null) return _ayahCache!;
    final raw = overrideAyahRecitersPath != null
        ? File(overrideAyahRecitersPath!).readAsStringSync(encoding: utf8)
        : await rootBundle.loadString('assets/data/ayah_reciters.json');
    final decoded = jsonDecode(raw) as Map<String, dynamic>;
    final list = (decoded['reciters'] as List<dynamic>)
        .map((e) => AyahReciter.fromJson(e as Map<String, dynamic>))
        .toList(growable: false);
    _ayahCache = list;
    return list;
  }

  Future<File> _cacheFile() async {
    final support = await getApplicationSupportDirectory();
    final dir = Directory(p.join(support.path, 'audio'))
      ..createSync(recursive: true);
    return File(p.join(dir.path, 'mp3quran_reciters_ar.json'));
  }

  /// Returns cached MP3Quran reciters immediately when offline or cached,
  /// fetching fresh data over HTTPS when [forceRefresh] or no cache exists.
  Future<List<Mp3QuranReciter>> getMp3QuranReciters({
    bool forceRefresh = false,
  }) async {
    if (!forceRefresh && _mp3QuranCache != null) return _mp3QuranCache!;

    File? cache;
    try {
      cache = await _cacheFile();
    } catch (_) {
      cache = null;
    }

    if (!forceRefresh && cache != null && cache.existsSync() && cache.lengthSync() > 100) {
      try {
        final parsed = _parseMp3QuranPayload(cache.readAsStringSync(encoding: utf8));
        if (parsed.isNotEmpty) {
          _mp3QuranCache = parsed;
          return parsed;
        }
      } catch (_) {
        // Fall through to live refresh
      }
    }

    try {
      final response = await _client
          .get(
            Uri.parse(_mp3QuranUrl),
            headers: {'User-Agent': 'NoorApp/1.0'},
          )
          .timeout(const Duration(seconds: 20));
      if (response.statusCode == 200) {
        final body = utf8.decode(response.bodyBytes);
        final parsed = _parseMp3QuranPayload(body);
        if (parsed.isNotEmpty) {
          _mp3QuranCache = parsed;
          if (cache != null) {
            final tmp = File('${cache.path}.tmp');
            await tmp.writeAsString(body, encoding: utf8, flush: true);
            if (cache.existsSync()) cache.deleteSync();
            await tmp.rename(cache.path);
          }
          return parsed;
        }
      }
    } catch (_) {
      // Fall back to existing disk cache if present
      if (cache != null && cache.existsSync()) {
        final parsed = _parseMp3QuranPayload(cache.readAsStringSync(encoding: utf8));
        if (parsed.isNotEmpty) {
          _mp3QuranCache = parsed;
          return parsed;
        }
      }
    }

    return _mp3QuranCache ?? const [];
  }

  List<Mp3QuranReciter> _parseMp3QuranPayload(String rawJson) {
    final map = jsonDecode(rawJson) as Map<String, dynamic>;
    final list = (map['reciters'] as List<dynamic>? ?? const [])
        .map((e) => Mp3QuranReciter.fromJson(e as Map<String, dynamic>))
        .where((r) => r.name.isNotEmpty && r.moshafs.isNotEmpty)
        .toList(growable: false);
    return list;
  }

  void dispose() {
    _ownedClient?.close();
    _ownedClient = null;
  }
}
