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

  group('Updater URL & SHA-256 security validation', () {
    test('allows only official GitHub HTTPS download hosts', () {
      expect(
        isTrustedUpdateDownloadUrl(
          'https://github.com/farisemad3030-sudo/noor-islamic-app/releases/download/v1.3.0/noor.apk',
        ),
        isTrue,
      );
      expect(
        isTrustedUpdateDownloadUrl(
          'https://objects.githubusercontent.com/github-production-release-asset/noor.apk',
        ),
        isTrue,
      );
      // Reject HTTP, spoofed subdomains, arbitrary domains, and file URIs
      expect(
        isTrustedUpdateDownloadUrl(
          'http://github.com/farisemad3030-sudo/noor-islamic-app/releases/download/v1.3.0/noor.apk',
        ),
        isFalse,
      );
      expect(
        isTrustedUpdateDownloadUrl('https://github.com.evil.com/noor.apk'),
        isFalse,
      );
      expect(
        isTrustedUpdateDownloadUrl('https://evil.example.com/noor.apk'),
        isFalse,
      );
      expect(
        isTrustedUpdateDownloadUrl('file:///data/local/tmp/noor.apk'),
        isFalse,
      );
    });

    test('parses valid sha256 digests and rejects invalid formats', () {
      const validHex =
          '68a7d9a7112d31318469869581518211e36e7712a373a22e2131469fcd24add6';
      expect(parseGitHubSha256Digest('sha256:$validHex'), validHex);
      expect(
        parseGitHubSha256Digest('SHA256:${validHex.toUpperCase()}'),
        validHex,
      );
      expect(parseGitHubSha256Digest('md5:123456'), isNull);
      expect(parseGitHubSha256Digest('sha256:tooshort'), isNull);
      expect(parseGitHubSha256Digest(null), isNull);
    });
  });

  group('AppReleaseInfo.fromGitHubJson', () {
    test('picks preferred arm64/release APK asset and extracts SHA-256 digest', () {
      const expectedHash =
          '68a7d9a7112d31318469869581518211e36e7712a373a22e2131469fcd24add6';
      final json = <String, dynamic>{
        'tag_name': 'v1.3.0',
        'draft': false,
        'body': '- إضافة أصوات أذان الحرم المكي والعفاسي\n- تحسين الإشعارات',
        'html_url':
            'https://github.com/farisemad3030-sudo/noor-islamic-app/releases/tag/v1.3.0',
        'assets': [
          {
            'name': 'checksums.txt',
            'size': 256,
            'browser_download_url':
                'https://github.com/farisemad3030-sudo/noor-islamic-app/releases/download/v1.3.0/checksums.txt',
          },
          {
            'name': 'app-universal.apk',
            'size': 45000000,
            'browser_download_url':
                'https://github.com/farisemad3030-sudo/noor-islamic-app/releases/download/v1.3.0/app-universal.apk',
          },
          {
            'name': 'noor-v1.3.0-arm64-release.apk',
            'size': 31457280,
            'digest': 'sha256:$expectedHash',
            'browser_download_url':
                'https://github.com/farisemad3030-sudo/noor-islamic-app/releases/download/v1.3.0/noor-v1.3.0-arm64-release.apk',
          },
        ],
      };

      final release = AppReleaseInfo.fromGitHubJson(json);
      expect(release, isNotNull);
      expect(release!.tagName, 'v1.3.0');
      expect(release.version, '1.3.0');
      expect(release.apkFileName, 'noor-v1.3.0-arm64-release.apk');
      expect(release.expectedSha256, expectedHash);
      expect(release.apkSizeMb, closeTo(30.0, 0.01));
      expect(release.releaseNotes, contains('أذان الحرم المكي'));
    });

    test('returns null when release is draft, has no APK, or uses untrusted URL', () {
      expect(
        AppReleaseInfo.fromGitHubJson({
          'tag_name': 'v1.3.0',
          'draft': true,
          'assets': [
            {
              'name': 'app-release.apk',
              'size': 1000,
              'browser_download_url':
                  'https://github.com/farisemad3030-sudo/noor-islamic-app/releases/download/v1.3.0/app-release.apk',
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
              'name': 'app-release.apk',
              'size': 1000,
              'browser_download_url': 'https://evil.example.com/app-release.apk',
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
              'browser_download_url':
                  'https://github.com/farisemad3030-sudo/noor-islamic-app/releases/download/v1.3.0/notes.txt',
            },
          ],
        }),
        isNull,
      );
    });
  });
}
