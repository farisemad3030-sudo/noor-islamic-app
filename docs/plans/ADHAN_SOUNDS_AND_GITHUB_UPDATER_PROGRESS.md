# Noor (`نور`) — Adhan & Iqama Sounds + GitHub In-App Updater Progress

> **Created:** 2026-12-04 · **Status:** ✅ Completed & Installed on Device

---

## Scope & Checklist

| # | Area | Requirement | Target Files | Status |
| :---: | :--- | :--- | :--- | :---: |
| **1** | **Bundle 4 New Sounds** | Bundled `adhan_makkah.mp3` (Ali Mulla), `adhan_alafasy.mp3` (Mishary Alafasy), `iqama_short_1.mp3` (29s), `iqama_short_2.mp3` (43s) alongside existing `adhan_full.ogg` (Classic) and `iqama_chime.wav` (Gentle Chime); removed disliked `adhan_short.ogg` with safe legacy fallback (`adhan_short` → `iqama_short_1`). | `android/app/src/main/res/raw/*`, `AdhanPlaybackService.kt`, `AdhanBridge.kt` | ✅ Done |
| **2** | **Sound Picker + Live Preview** | Added bottom-sheet sound picker (`_SoundPickerSheet`) with live Play/Stop preview buttons (`🔊`/`⏹` on `USAGE_MEDIA`) for: (a) All-prayers Adhan sound, (b) All-prayers Iqama sound, and (c) per-prayer Adhan & Iqama overrides. | `lib/features/prayer/prayer_models.dart`, `adhan_bridge.dart`, `prayer_settings_screen.dart` | ✅ Done |
| **3** | **Native Android APK Updater** | Added `REQUEST_INSTALL_PACKAGES`, `FileProvider` (`res/xml/file_paths.xml`), and `AppUpdateBridge.kt` (`app/updater`: installed version reader, Android 8+ install permission check/settings, `FileProvider` APK installer intent, update notification channel `noor_app_updates_channel`). | `AndroidManifest.xml`, `res/xml/file_paths.xml`, `MainActivity.kt`, `updater/AppUpdateBridge.kt` | ✅ Done |
| **4** | **Flutter GitHub Releases Updater** | Implemented `AppUpdateService` (queries `farisemad3030-sudo/noor-islamic-app/releases/latest`, semver comparison, streaming APK download with live progress & `.part` atomic rename) + RTL `AppUpdateDialog` + auto-check on launch (12h throttle, skipped in `FLUTTER_TEST`) + manual "التحقق من التحديثات" tile in `MoreScreen`. | `lib/core/update/app_update_service.dart`, `app_update_dialog.dart`, `lib/core/router.dart`, `lib/app.dart`, `lib/features/more/more_screen.dart` | ✅ Done |
| **5** | **Tests & Verification** | Updated `test/extras_test.dart` (6 sounds, `withAllPrayersIqamaSound`, legacy `adhan_short` migration) + added `test/app_update_test.dart` (`isVersionNewer`, `AppReleaseInfo.fromGitHubJson`). Verified `flutter analyze`, `flutter test`, Kotlin build, and release APK install. | `test/extras_test.dart`, `test/app_update_test.dart` | ✅ Done |

---

## Verification Gate

- [x] `flutter analyze` — **0 issues**
- [x] `flutter test` — **76 / 76 passed**
- [x] `cd android && ./gradlew :app:compileDebugKotlin` — **BUILD SUCCESSFUL**
- [x] `flutter build apk --release --target-platform android-arm64` — **Built (`81.7 MB`) & installed on `KFBQPRP7IFZT4H9H` (`M2101K7BG`)**
