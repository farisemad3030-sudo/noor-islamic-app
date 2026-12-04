# Security Policy

## Supported Versions

| Version | Supported |
| :--- | :---: |
| `1.3.x` (latest) | ✅ Yes |
| `< 1.3.0` | ❌ Please upgrade to the latest release |

---

## Reporting a Vulnerability

If you discover a security vulnerability in **Noor (`نور`)**, please **do not** open a public GitHub issue.

Instead, report it privately using one of the following channels:
1. **GitHub Private Vulnerability Reporting** (preferred): Go to the **Security** tab of this repository and click **Report a vulnerability**.
2. **Direct Contact:** `FarisEmad2019@gmail.com` with the subject `[SECURITY] Noor Islamic App`.

Please include steps to reproduce, affected version/Android OS, and potential impact. We aim to acknowledge reports within 48 hours and release a verified fix promptly.

---

## Verifying Official Release APKs

Every official APK published on [GitHub Releases](https://github.com/farisemad3030-sudo/noor-islamic-app/releases) is signed with our permanent release certificate and includes a GitHub-generated `SHA-256` asset digest.

Before installing manually, you can verify the APK signing certificate using Android's `apksigner`:

```bash
apksigner verify --print-certs noor-v1.3.3-arm64-release.apk
```

Confirm it matches **exactly**:
- **Signer DN:** `CN=Noor Islamic App, OU=Mobile, O=Faris, L=Cairo, ST=Cairo, C=EG`
- **SHA-256 Digest:**
  ```text
  743c7f368e6c00d9be3a5579773dc801d674be0082860c996fbf4fa92b47dfac
  ```

---

## Built-In Security Architecture

Noor is engineered with defense-in-depth across Android, Flutter, and CI:

- **Zero Trackers & Offline-First Privacy:** Zero ads, zero analytics SDKs, zero user accounts, and zero background telemetry.
- **Release Code & Resource Hardening:** Android R8 minification (`isMinifyEnabled = true`) and resource shrinking (`isShrinkResources = true`) with explicit `proguard-rules.pro` and `keep.xml`.
- **Transport Security:** `android:usesCleartextTraffic="false"` and `res/xml/network_security_config.xml` enforce HTTPS-only traffic trusting system CAs in release builds.
- **Backup Protection:** `android:allowBackup="false"` prevents unauthorized ADB/cloud extraction of app preferences and local data.
- **Hardened In-App Updater:**
  - Enforces HTTPS on official GitHub release hosts (`github.com` / `*.githubusercontent.com`).
  - Performs streaming cryptographic **SHA-256** verification against GitHub's release asset `digest` before installation.
  - Enforces strict canonical path containment inside `<cache>/updates/*.apk` via least-privilege `FileProvider`.
- **Component & Intent Safety:**
  - `MainActivity` validates `noor_open_route` against an explicit internal route allowlist.
  - `BootAndTimeReceiver` validates incoming system broadcast actions against an explicit allowlist.
  - 100% of Android `PendingIntent` instances use `FLAG_IMMUTABLE`.
  - 100% of SQLite queries use parameterized bindings (`?`).
- **Cryptographically Locked Religious Data:** Quran text, Tafsir, Mushaf layout, Azkar, and KFGQPC Uthmanic Script HAFS font are SHA-256 locked in `assets/data/MANIFEST.json` and verified by automated CI tests.
