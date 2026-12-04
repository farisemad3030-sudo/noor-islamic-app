import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../storage/theme_provider.dart';

const String kGitHubUpdateOwner = 'farisemad3030-sudo';
const String kGitHubUpdateRepo = 'noor-islamic-app';

const Set<String> _trustedUpdateHosts = {
  'github.com',
  'objects.githubusercontent.com',
  'release-assets.githubusercontent.com',
  'github-releases.githubusercontent.com',
};

/// Validates that an APK download URL uses HTTPS and points exclusively to
/// official GitHub release hosts.
bool isTrustedUpdateDownloadUrl(String rawUrl) {
  final uri = Uri.tryParse(rawUrl.trim());
  if (uri == null || uri.scheme != 'https') return false;
  final host = uri.host.toLowerCase();
  if (_trustedUpdateHosts.contains(host)) return true;
  return host.endsWith('.githubusercontent.com');
}

/// Extracts a 64-char lowercase hex SHA-256 digest from GitHub's `digest`
/// field (`"sha256:<hex>"`), or returns `null` if absent/invalid.
String? parseGitHubSha256Digest(String? rawDigest) {
  if (rawDigest == null) return null;
  final trimmed = rawDigest.trim().toLowerCase();
  if (!trimmed.startsWith('sha256:')) return null;
  final hex = trimmed.substring('sha256:'.length);
  if (hex.length != 64 || !RegExp(r'^[0-9a-f]{64}$').hasMatch(hex)) {
    return null;
  }
  return hex;
}

/// Compares semantic versions like `v1.3.0` vs `1.2.0+8`.
/// Returns `true` strictly when [remoteTag] is newer than [currentVersion].
bool isVersionNewer(String remoteTag, String currentVersion) {
  final remote = _parseSemverParts(remoteTag);
  final current = _parseSemverParts(currentVersion);
  if (remote == null || current == null) return false;
  final maxLen = remote.length > current.length ? remote.length : current.length;
  for (var i = 0; i < maxLen; i++) {
    final r = i < remote.length ? remote[i] : 0;
    final c = i < current.length ? current[i] : 0;
    if (r != c) return r > c;
  }
  return false;
}

List<int>? _parseSemverParts(String raw) {
  var cleaned = raw.trim();
  if (cleaned.isEmpty) return null;
  if (cleaned.startsWith('v') || cleaned.startsWith('V')) {
    cleaned = cleaned.substring(1);
  }
  // Drop build metadata (+8) and pre-release suffix (-beta.1)
  final plusIdx = cleaned.indexOf('+');
  if (plusIdx != -1) cleaned = cleaned.substring(0, plusIdx);
  final dashIdx = cleaned.indexOf('-');
  if (dashIdx != -1) cleaned = cleaned.substring(0, dashIdx);
  if (cleaned.isEmpty) return null;

  final segments = cleaned.split('.');
  final parts = <int>[];
  for (final seg in segments) {
    final n = int.tryParse(seg);
    if (n == null || n < 0) return null;
    parts.add(n);
  }
  return parts.isEmpty ? null : parts;
}

String normalizeVersionLabel(String raw) {
  final trimmed = raw.trim();
  if (trimmed.startsWith('v') || trimmed.startsWith('V')) {
    return trimmed.substring(1);
  }
  return trimmed;
}

class AppVersionInfo {
  const AppVersionInfo({
    required this.versionName,
    required this.versionCode,
  });

  final String versionName;
  final int versionCode;

  String get displayLabel => 'v$versionName';
}

class AppReleaseInfo {
  const AppReleaseInfo({
    required this.tagName,
    required this.version,
    required this.releaseNotes,
    required this.apkDownloadUrl,
    required this.apkFileName,
    required this.apkBytes,
    required this.htmlUrl,
    this.expectedSha256,
  });

  final String tagName;
  final String version;
  final String releaseNotes;
  final String apkDownloadUrl;
  final String apkFileName;
  final int apkBytes;
  final String htmlUrl;
  final String? expectedSha256;

  double get apkSizeMb => apkBytes / (1024 * 1024);

  /// Parses GitHub `/releases/latest` JSON and picks the best Android `.apk` asset.
  static AppReleaseInfo? fromGitHubJson(Map<String, dynamic> json) {
    final tagName = (json['tag_name'] as String?)?.trim() ?? '';
    if (tagName.isEmpty) return null;
    if (json['draft'] == true) return null;

    final assetsRaw = json['assets'];
    if (assetsRaw is! List) return null;

    Map<String, dynamic>? chosenApk;
    var bestScore = -1;
    for (final item in assetsRaw) {
      if (item is! Map<String, dynamic>) continue;
      final name = (item['name'] as String?)?.trim() ?? '';
      final url = (item['browser_download_url'] as String?)?.trim() ?? '';
      if (!name.toLowerCase().endsWith('.apk') ||
          !isTrustedUpdateDownloadUrl(url)) {
        continue;
      }

      final lower = name.toLowerCase();
      var score = 1;
      if (lower.contains('arm64')) score += 4;
      if (lower.contains('release')) score += 2;
      if (lower.contains('noor')) score += 1;
      if (score > bestScore) {
        bestScore = score;
        chosenApk = item;
      }
    }

    if (chosenApk == null) return null;

    final fileName = (chosenApk['name'] as String).trim();
    final downloadUrl = (chosenApk['browser_download_url'] as String).trim();
    final size = (chosenApk['size'] as num?)?.toInt() ?? 0;
    final expectedSha256 =
        parseGitHubSha256Digest(chosenApk['digest'] as String?);
    final notes = (json['body'] as String?)?.trim() ?? '';
    final htmlUrl = (json['html_url'] as String?)?.trim() ?? '';

    return AppReleaseInfo(
      tagName: tagName,
      version: normalizeVersionLabel(tagName),
      releaseNotes: notes,
      apkDownloadUrl: downloadUrl,
      apkFileName: fileName,
      apkBytes: size,
      htmlUrl: htmlUrl,
      expectedSha256: expectedSha256,
    );
  }
}

enum AppUpdateStatus {
  updateAvailable,
  upToDate,
  noReleaseYet,
  offlineOrError,
  skippedThrottled,
}

class AppUpdateCheckResult {
  const AppUpdateCheckResult({
    required this.status,
    required this.currentVersion,
    this.release,
    this.errorMessage,
  });

  final AppUpdateStatus status;
  final String currentVersion;
  final AppReleaseInfo? release;
  final String? errorMessage;
}

class AppUpdateBridgeClient {
  const AppUpdateBridgeClient();

  static const _channel = MethodChannel('app/updater');

  Future<AppVersionInfo> getAppVersion() async {
    try {
      final map = await _channel.invokeMethod<Map<Object?, Object?>>(
        'getAppVersion',
      );
      if (map == null) {
        return const AppVersionInfo(versionName: '1.2.0', versionCode: 8);
      }
      return AppVersionInfo(
        versionName: (map['versionName'] as String?) ?? '1.2.0',
        versionCode: (map['versionCode'] as num?)?.toInt() ?? 8,
      );
    } on MissingPluginException {
      return const AppVersionInfo(versionName: '1.2.0', versionCode: 8);
    } on PlatformException {
      return const AppVersionInfo(versionName: '1.2.0', versionCode: 8);
    }
  }

  Future<bool> canInstallPackages() async {
    try {
      final allowed = await _channel.invokeMethod<bool>('canInstallPackages');
      return allowed ?? true;
    } on MissingPluginException {
      return true;
    } on PlatformException {
      return false;
    }
  }

  Future<void> openInstallPermissionSettings() async {
    try {
      await _channel.invokeMethod<void>('openInstallPermissionSettings');
    } on MissingPluginException {
      // Ignored in tests
    } on PlatformException {
      // Ignored
    }
  }

  Future<bool> installApk(String filePath) async {
    try {
      final ok = await _channel.invokeMethod<bool>('installApk', {
        'filePath': filePath,
      });
      return ok ?? false;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }

  Future<void> showUpdateNotification({
    required String version,
    required String notes,
  }) async {
    try {
      await _channel.invokeMethod<void>('showUpdateNotification', {
        'version': version,
        'notes': notes,
      });
    } on MissingPluginException {
      // Ignored in tests
    } on PlatformException {
      // Ignored
    }
  }
}

class AppUpdateService {
  AppUpdateService({
    required this.prefs,
    required this.bridge,
    this.owner = kGitHubUpdateOwner,
    this.repo = kGitHubUpdateRepo,
    http.Client? httpClient,
  }) : _httpClient = httpClient ?? http.Client();

  static const _lastCheckKey = 'noor_last_update_check_ms';
  static const _notifiedTagKey = 'noor_notified_update_tag';
  static const Duration autoCheckCooldown = Duration(hours: 12);

  final SharedPreferences prefs;
  final AppUpdateBridgeClient bridge;
  final String owner;
  final String repo;
  final http.Client _httpClient;

  Uri get latestReleaseUri => Uri.parse(
        'https://api.github.com/repos/$owner/$repo/releases/latest',
      );

  Future<AppVersionInfo> getInstalledVersion() => bridge.getAppVersion();

  bool hasAlreadyNotifiedTag(String tagName) =>
      prefs.getString(_notifiedTagKey) == tagName;

  Future<void> markTagNotified(String tagName) async {
    await prefs.setString(_notifiedTagKey, tagName);
  }

  Future<AppUpdateCheckResult> checkForUpdate({bool force = false}) async {
    final versionInfo = await bridge.getAppVersion();

    if (!force) {
      final lastMs = prefs.getInt(_lastCheckKey) ?? 0;
      final nowMs = DateTime.now().millisecondsSinceEpoch;
      if (nowMs - lastMs < autoCheckCooldown.inMilliseconds) {
        return AppUpdateCheckResult(
          status: AppUpdateStatus.skippedThrottled,
          currentVersion: versionInfo.versionName,
        );
      }
    }

    try {
      final response = await _httpClient.get(
        latestReleaseUri,
        headers: const {
          'Accept': 'application/vnd.github+json',
          'User-Agent': 'NoorIslamicApp-Updater',
        },
      ).timeout(const Duration(seconds: 12));

      await prefs.setInt(
        _lastCheckKey,
        DateTime.now().millisecondsSinceEpoch,
      );

      if (response.statusCode == 404) {
        return AppUpdateCheckResult(
          status: AppUpdateStatus.noReleaseYet,
          currentVersion: versionInfo.versionName,
        );
      }

      if (response.statusCode != 200) {
        return AppUpdateCheckResult(
          status: AppUpdateStatus.offlineOrError,
          currentVersion: versionInfo.versionName,
          errorMessage: 'HTTP ${response.statusCode}',
        );
      }

      final decoded = jsonDecode(response.body);
      if (decoded is! Map<String, dynamic>) {
        return AppUpdateCheckResult(
          status: AppUpdateStatus.offlineOrError,
          currentVersion: versionInfo.versionName,
          errorMessage: 'Invalid response format',
        );
      }

      final release = AppReleaseInfo.fromGitHubJson(decoded);
      if (release == null) {
        return AppUpdateCheckResult(
          status: AppUpdateStatus.noReleaseYet,
          currentVersion: versionInfo.versionName,
        );
      }

      if (isVersionNewer(release.tagName, versionInfo.versionName)) {
        return AppUpdateCheckResult(
          status: AppUpdateStatus.updateAvailable,
          currentVersion: versionInfo.versionName,
          release: release,
        );
      }

      return AppUpdateCheckResult(
        status: AppUpdateStatus.upToDate,
        currentVersion: versionInfo.versionName,
        release: release,
      );
    } on TimeoutException {
      return AppUpdateCheckResult(
        status: AppUpdateStatus.offlineOrError,
        currentVersion: versionInfo.versionName,
        errorMessage: 'انتهت مهلة الاتصال بالخادم',
      );
    } catch (e) {
      return AppUpdateCheckResult(
        status: AppUpdateStatus.offlineOrError,
        currentVersion: versionInfo.versionName,
        errorMessage: e.toString(),
      );
    }
  }

  /// Downloads the release APK into `<cache>/updates/` with live byte progress,
  /// enforces HTTPS GitHub hosts, and verifies SHA-256 digest when provided.
  /// Returns `null` if cancelled by caller.
  Future<File?> downloadApk(
    AppReleaseInfo release, {
    required void Function(int received, int total) onProgress,
    bool Function()? isCancelled,
  }) async {
    if (!isTrustedUpdateDownloadUrl(release.apkDownloadUrl)) {
      throw const HttpException('رابط التحديث غير موثوق (يجب أن يكون عبر GitHub HTTPS)');
    }

    final cacheDir = await getTemporaryDirectory();
    final updatesDir = Directory('${cacheDir.path}/updates');
    if (!await updatesDir.exists()) {
      await updatesDir.create(recursive: true);
    }

    // Clean up stale APK / .part files from previous updates to keep cache light
    await for (final entity in updatesDir.list()) {
      if (entity is File) {
        try {
          await entity.delete();
        } catch (_) {}
      }
    }

    var safeName = release.apkFileName
        .replaceAll(RegExp(r'[^A-Za-z0-9._-]'), '_')
        .replaceAll('..', '_');
    if (!safeName.toLowerCase().endsWith('.apk')) {
      safeName = '$safeName.apk';
    }
    final finalFile = File('${updatesDir.path}/$safeName');
    final partFile = File('${finalFile.path}.part');

    final request = http.Request('GET', Uri.parse(release.apkDownloadUrl))
      ..headers['User-Agent'] = 'NoorIslamicApp-Updater';

    final streamed = await _httpClient.send(request).timeout(
      const Duration(seconds: 25),
    );
    if (streamed.statusCode != 200) {
      throw HttpException('تعذّر تحميل ملف التحديث (HTTP ${streamed.statusCode})');
    }

    final total = streamed.contentLength ?? release.apkBytes;
    var received = 0;
    final sink = partFile.openWrite();
    try {
      await for (final chunk in streamed.stream) {
        if (isCancelled != null && isCancelled()) {
          await sink.close();
          if (await partFile.exists()) await partFile.delete();
          return null;
        }
        sink.add(chunk);
        received += chunk.length;
        onProgress(received, total);
      }
      await sink.flush();
      await sink.close();
    } catch (e) {
      try {
        await sink.close();
      } catch (_) {}
      if (await partFile.exists()) {
        try {
          await partFile.delete();
        } catch (_) {}
      }
      rethrow;
    }

    if (received <= 0 ||
        (release.apkBytes > 0 && received != release.apkBytes)) {
      if (await partFile.exists()) await partFile.delete();
      throw const FileSystemException('ملف التحديث غير مكتمل — يُرجى المحاولة مجدداً');
    }

    // Cryptographic SHA-256 integrity verification against GitHub release asset digest
    if (release.expectedSha256 != null) {
      final actualDigest = (await sha256.bind(partFile.openRead()).first)
          .toString()
          .toLowerCase();
      if (actualDigest != release.expectedSha256) {
        if (await partFile.exists()) await partFile.delete();
        throw const FileSystemException(
          'فشل التحقق من سلامة ملف التحديث (SHA-256 غير مطابق)',
        );
      }
    }

    if (await finalFile.exists()) {
      await finalFile.delete();
    }
    return partFile.rename(finalFile.path);
  }
}

final appUpdateBridgeProvider = Provider<AppUpdateBridgeClient>((ref) {
  return const AppUpdateBridgeClient();
});

final appUpdateServiceProvider = Provider<AppUpdateService>((ref) {
  final prefs = ref.watch(sharedPreferencesProvider);
  final bridge = ref.watch(appUpdateBridgeProvider);
  return AppUpdateService(prefs: prefs, bridge: bridge);
});

final installedAppVersionProvider = FutureProvider<AppVersionInfo>((ref) {
  return ref.watch(appUpdateBridgeProvider).getAppVersion();
});
