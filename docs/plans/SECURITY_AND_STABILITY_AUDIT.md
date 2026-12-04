# Noor (`نور`) — Security & Stability Hardening Audit

> **Date:** 2026-12-04 · **Skills Applied:** `mobile-security-coder`, `security-auditor`, `security-scanning-security-hardening`, `error-handling-patterns`, `application-performance-performance-optimization`, `verification-before-completion` · **Status:** ✅ Completed, Verified & Installed

---

## Security Findings & Remediations

| # | Severity | Finding | Fix Applied | Status |
| :---: | :---: | :--- | :--- | :---: |
| **S1** | **High** | Release APK had no R8 code shrinking/obfuscation (`isMinifyEnabled` unset) | Enabled `isMinifyEnabled = true`, `isShrinkResources = true`, added `android/app/proguard-rules.pro` and hardened `res/raw/keep.xml` | ✅ Done |
| **S2** | **High** | `AndroidManifest.xml` left `allowBackup` default (`true`) and lacked HTTPS-only `networkSecurityConfig` / `usesCleartextTraffic="false"` | Set `android:allowBackup="false"`, `android:usesCleartextTraffic="false"`, and added `res/xml/network_security_config.xml` (TLS-only, system CAs) | ✅ Done |
| **S3** | **High** | GitHub auto-updater did not verify cryptographic SHA-256 digest of downloaded APK or restrict download URLs to trusted HTTPS GitHub hosts | Added streaming SHA-256 verification against GitHub `digest` (`sha256:...`) + strict HTTPS & GitHub host allowlist + canonical `<cache>/updates/*.apk` path containment in `AppUpdateBridge.kt` + least-privilege `file_paths.xml` | ✅ Done |
| **S4** | **Medium** | Exported `MainActivity` accepted arbitrary `noor_open_route` intent extra without validation | Validated `noor_open_route` against explicit `ALLOWED_LAUNCH_ROUTES` allowlist in `MainActivity.kt` | ✅ Done |
| **S5** | **Medium** | Exported `BootAndTimeReceiver` did not validate incoming broadcast `intent.action` | Validated `intent?.action` against 6 expected system actions (`ALLOWED_ACTIONS`) before executing | ✅ Done |
| **S6** | **Low** | `AudioDownloadService` joined `reciterFolder` into filesystem path without sanitizing path separators / `..` | Added strict `_safeFolderSegment()` sanitizer to prevent path traversal | ✅ Done |

---

## Stability & Reliability Findings & Remediations

| # | Area | Finding | Fix Applied | Status |
| :---: | :--- | :--- | :--- | :---: |
| **R1** | **Flutter Crash Safety** | `main.dart` lacked `FlutterError.onError`, `PlatformDispatcher.instance.onError`, and custom `ErrorWidget.builder` | Installed global error boundaries + graceful Arabic RTL recovery `ErrorWidget` | ✅ Done |
| **R2** | **Mushaf Memory Stability** | Default `ImageCache` (1000 images / 100 MB) could spike RAM during rapid 604-page Mushaf swiping on 4 GB phones | Capped `PaintingBinding.instance.imageCache` (`maximumSize = 36`, `maximumSizeBytes = 64 MB`) | ✅ Done |
| **R3** | **Adhan WakeLock Timeout** | `AdhanPlaybackService` WakeLock was 4:00 (240s), 2s shorter than Makkah Ali Mulla Adhan (4:02 / 242s) | Raised WakeLock safety timeout to 5:00 (300s) + closed `AssetFileDescriptor` via `.use {}` | ✅ Done |
| **R4** | **Android 12–15 FGS Safety** | `AdhanPlaybackService.start()` did not catch `ForegroundServiceStartNotAllowedException` / `SecurityException` | Guarded `startForegroundService` + isolated steps inside `AdhanAlarmReceiver` & `BootAndTimeReceiver` so alarms/countdowns never abort | ✅ Done |

---

## Verification Gate

- [x] `flutter analyze` — **0 issues**
- [x] `flutter test` — **78 / 78 passed** (including new URL allowlist & SHA-256 digest tests in `test/app_update_test.dart`)
- [x] `cd android && ./gradlew :app:compileDebugKotlin` — **BUILD SUCCESSFUL**
- [x] `flutter build apk --release --target-platform android-arm64` (R8 minified + shrunk + release-signed) — **Built & installed on `KFBQPRP7IFZT4H9H` with zero startup crashes**
- [x] Verified all 6 Adhan/Iqama audio assets preserved intact inside R8-shrunk APK
