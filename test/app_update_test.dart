import 'package:flutter_test/flutter_test.dart';
import 'package:noor/core/update/app_update_service.dart';

void main() {
  group('isVersionNewer', () {
    test('detects strictly newer major/minor/patch versions', () {
      expect(isVersionNewer('v1.3.0', '1.2.0'), isTrue);
      expect(isVersionNewer('1.2.1', '1.2.0'), isTrue);
      expect(isVersionNewer('v2.0.0', '1.9.9'), isTrue);
      expect(isVersionNewer('v1.2.1', '1.2.0+8'), isTrue);
      expect(isVersionNewer('V1.10.0', '1.2.9'), isTrue);
    });

    test('returns false for equal, older, or malformed versions', () {
      expect(isVersionNewer('v1.2.0', '1.2.0'), isFalse);
      expect(isVersionNewer('v1.2.0', '1.2.0+8'), isFalse);
      expect(isVersionNewer('v1.1.9', '1.2.0'), isFalse);
      expect(isVersionNewer('v0.9.0', '1.0.0'), isFalse);
      expect(isVersionNewer('release-latest', '1.2.0'), isFalse);
      expect(isVersionNewer('', '1.2.0'), isFalse);
    });
  });

  group('AppReleaseInfo.fromGitHubJson', () {
    test('picks preferred arm64/release APK asset and extracts metadata', () {
      final json = <String, dynamic>{
        'tag_name': 'v1.3.0',
        'draft': false,
        'body': '- إضافة أصوات أذان الحرم المكي والعفاسي\n- تحسين الإشعارات',
        'html_url': 'https://github.com/farisemad3030-sudo/noor-islamic-app/releases/tag/v1.3.0',
        'assets': [
          {
            'name': 'checksums.txt',
            'size': 256,
            'browser_download_url': 'https://example.com/checksums.txt',
          },
          {
            'name': 'app-universal.apk',
            'size': 45000000,
            'browser_download_url': 'https://example.com/app-universal.apk',
          },
          {
            'name': 'noor-v1.3.0-arm64-release.apk',
            'size': 31457280,
            'browser_download_url':
                'https://example.com/noor-v1.3.0-arm64-release.apk',
          },
        ],
      };

      final release = AppReleaseInfo.fromGitHubJson(json);
      expect(release, isNotNull);
      expect(release!.tagName, 'v1.3.0');
      expect(release.version, '1.3.0');
      expect(release.apkFileName, 'noor-v1.3.0-arm64-release.apk');
      expect(
        release.apkDownloadUrl,
        'https://example.com/noor-v1.3.0-arm64-release.apk',
      );
      expect(release.apkSizeMb, closeTo(30.0, 0.01));
      expect(release.releaseNotes, contains('أذان الحرم المكي'));
    });

    test('returns null when release is draft or has no APK asset', () {
      expect(
        AppReleaseInfo.fromGitHubJson({
          'tag_name': 'v1.3.0',
          'draft': true,
          'assets': [
            {
              'name': 'app-release.apk',
              'size': 1000,
              'browser_download_url': 'https://example.com/app-release.apk',
            },
          ],
        }),
        isNull,
      );

      expect(
        AppReleaseInfo.fromGitHubJson({
          'tag_name': 'v1.3.0',
          'draft': false,
          'assets': [
            {
              'name': 'notes.txt',
              'size': 100,
              'browser_download_url': 'https://example.com/notes.txt',
            },
          ],
        }),
        isNull,
      );
    });
  });
}
