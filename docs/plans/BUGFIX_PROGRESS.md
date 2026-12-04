# Noor (`نور`) — Bug Fix & Optimization Progress (`BUGFIX_PROGRESS.md`)

> **Date:** 2026-11-25 · **Target Release:** `v1.1.2+7` · **Status:** ✅ **All 20 tracked fixes & Mushaf 1441H upgrade implemented & verified**

---

## 1. Summary Board

| ID | Priority | Category | Summary | Status |
| :--- | :---: | :--- | :--- | :---: |
| **BUG-01** | P0 | Release | Configured release keystore loading via `android/key.properties` (with `.gitignore` rules for `key.properties`, `*.jks`, `*.keystore`) and safe dev fallback | ✅ Fixed (needs user's `.jks` + `key.properties`) |
| **BUG-02** | P0 | Alarms | Implemented native rolling 7-day auto-rescheduling for both Adhan/Iqama (`AlarmStore.ensureRollingWindowScheduled`) and Azkar/Salawat (`ReminderBridge.ensureRollingWindowScheduled`) in receivers & boot; switched `PRE_ADHAN` to `setExactAndAllowWhileIdle` | ✅ Fixed & Verified |
| **BUG-03** | P0 | Qibla | Fixed inverted `flutter_compass` error-degree accuracy check (`QiblaMath.classifyAccuracy`: `<= 15°` High, `<= 30°` Med, `> 30° / <= 0` Low) + added Android `GeomagneticField` declination True-North correction | ✅ Fixed & Verified |
| **BUG-04** | P1 | Audio/Adhan | Added Android Audio Focus (`AUDIOFOCUS_GAIN_TRANSIENT` + `USAGE_ALARM`, API 26+ & legacy) in `AdhanPlaybackService` so Adhan pauses Quran playback cleanly | ✅ Fixed & Verified |
| **BUG-05** | P1 | Adhan UI | Removed unconditional `requestDismissKeyguard()` in `AdhanActivity` + guarded `AdhanPlaybackService.stop()` via `isServiceRunning` + `stopService()` to prevent Android 8+ background `IllegalStateException` | ✅ Fixed & Verified |
| **BUG-06** | P1 | Sync | Added `PrayedTrackerNotifier.syncFromNative()` and wired it to `AppLifecycleState.resumed` in `NoorApp` so lock-screen `صلّيت ✓` logs sync immediately | ✅ Fixed & Verified |
| **BUG-07** | P1 | Navigation | Added `noor_open_route` deep-link mapping (`morning`/`evening`/`sleep`/`salawat`) + `FLAG_ACTIVITY_SINGLE_TOP` in `ReminderAlarmReceiver` | ✅ Fixed & Verified |
| **BUG-08** | P1 | Manifest | Added Android 11+ `<queries>` entries for `mailto:` (`ACTION_SENDTO`) and all 7 OEM Auto-Start/Battery manager packages in `AndroidManifest.xml` | ✅ Fixed & Verified |
| **BUG-09** | P1 | Widgets | Replaced unverified hardcoded Kotlin `fallbackZikrList` in `WidgetStore.kt` with direct verbatim loader from SHA-256 locked `flutter_assets/assets/data/azkar.json` + startup pool sync in `NoorApp` | ✅ Fixed & Verified |
| **BUG-10** | P2 | RAM | Added `MushafFontService.downloadPageToDisk()` and updated `downloadAllPages()` to cache `.ttf` files to disk without loading all 604 font families into Skia/Impeller native RAM | ✅ Fixed & Verified |
| **BUG-11** | P2 | Performance | Replaced full `audioSnapshotProvider` watches with Riverpod `.select(...)` in `MushafPageReader`, `VerseListReader`, and `MushafReadAlongToolbar` to eliminate 5 Hz position-tick rebuilds; removed `prefetchNeighborPages` from `build()` | ✅ Fixed & Verified |
| **BUG-12** | P2 | Startup/APK | Added `MANIFEST.json` SHA-256 `.stamp` fast-path in `QuranRepository._copyAssetIfNeeded` (skips 11.5 MB cold-start `rootBundle.load()`) + pruned **2.13 MB** unused fonts (`SurahHeader.ttf`, `UthmanicHafs.ttf`) | ✅ Fixed & Verified |
| **BUG-13** | P2 | Audio | Added `_isBatchRunning` concurrency guard and `HTTP 416` stale `.part` auto-recovery in `AudioDownloadService`; passed `preload: false` to `just_audio` `setAudioSources` | ✅ Fixed & Verified |
| **BUG-14** | P2 | UX & Tooling | Eliminated up-to-59s `00:00:00` countdown stall at prayer transitions in `HomeScreen`; moved Qibla haptic out of `build()` & cached cardinal `TextPainter`s; fixed `sources_screen.dart` chapter count (`١٣٢` → `١٣٣`); added `--verify-only` flag to `tool/build_data.dart` | ✅ Fixed & Verified |
| **BUG-15** | P2 | Hygiene | Consolidated duplicated Arabic digits, Arabic search normalization, and `yyyy-MM-dd` date-key formatting into `lib/core/utils/arabic_utils.dart` | ✅ Fixed & Verified |
| **BUG-16** | P1 | Support UX | Pre-filled support email (`FarisEmad2019@gmail.com`) in `mailto:` & added unified bottom sheet (`showReportErrorSheet`) with **WhatsApp (`+20 102 093 3516`)**, **Gmail**, and **Copy** across Quran Tafsir, Azkar Reader, and Sources | ✅ Fixed & Verified |
| **BUG-17** | P1 | Quran Typography | Fixed detached Quranic waqf marks (`ۖ ۗ ۘ ۙ ۚ ۛ`, e.g. `صلى` in Al-Baqarah 2:5) via display-only `formatQuranTextForDisplay` (`U+202F` Narrow No-Break Space, zero `quran.db` mutation), switched `VerseListReader` / `TafsirSheet` to `TextAlign.start` + top clearance, and fixed `VerseListReader` AppBar title truncation | ✅ Fixed & Verified |
| **BUG-18** | P1 | Mushaf Smoothness | Upgraded `MushafPageReader` to `ValueNotifier` zero mid-swipe Scaffold rebuilds, GPU book-turn depth & spine-shadow `AnimatedBuilder`, custom critically-damped `_SmoothMushafPagePhysics`, and `±2` pre-warming | ✅ Fixed & Verified |
| **BUG-19** | P0 | Mushaf 1441H Pages | Bundled all 604 official KFGQPC 1441H Madinah Mushaf pages as clean two-ink transparent indexed PNGs (`assets/mushaf/p001..p604.png`, 180 DPI, 42.17 MB) with GPU Day/Night emerald-gold rendering (`kNightMushafColorFilter`), behind-ink Noor Gold ayah highlights (`mushaf_page_geometry.dart`), tap-to-Tafsir, and zero-conflict pinch-to-zoom (`_MushafScaleGestureRecognizer`) (`quran.db` & `mushaf_layout.db` SHA-256 100% untouched) | ✅ Fixed & Verified |
| **BUG-20** | P0 | Android 15 / MediaTek GPU & `U+06DF` Glyph | Fixed inverted/hollow transparent Mushaf pages on Redmi Note 10S (Android 15 / HyperOS / Mali-G76) by disabling ForceDark (`styles.xml` + `MainActivity.kt`), switching Flutter Android renderer to battle-tested Skia OpenGL (`EnableImpeller=false` in `AndroidManifest.xml`), converting Mushaf pages to clean two-ink transparent PNGs, tightening AppBar action spacing, and keeping Tanzil-compatible `Amiri` (fixing `UthmanicHafs` dotted-circle glyph on `U+06DF` in `خُذُوا۟`) | ✅ Fixed & Verified |

---

## 2. Detailed Engineering Log

### Batch 1 — Native Android Kotlin, Manifest & Gradle (`BUG-01`, `BUG-02`, `BUG-04`, `BUG-05`, `BUG-07`, `BUG-08`, `BUG-09`)
- **Files updated:**
  - `.gitignore`, `android/app/build.gradle.kts`
  - `android/app/src/main/AndroidManifest.xml`
  - `android/app/src/main/kotlin/com/faris/noor/adhan/AlarmStore.kt`
  - `android/app/src/main/kotlin/com/faris/noor/adhan/BootAndTimeReceiver.kt`
  - `android/app/src/main/kotlin/com/faris/noor/adhan/AdhanAlarmReceiver.kt`
  - `android/app/src/main/kotlin/com/faris/noor/adhan/AdhanPlaybackService.kt`
  - `android/app/src/main/kotlin/com/faris/noor/adhan/AdhanActivity.kt`
  - `android/app/src/main/kotlin/com/faris/noor/reminders/ReminderBridge.kt`
  - `android/app/src/main/kotlin/com/faris/noor/reminders/ReminderAlarmReceiver.kt`
  - `android/app/src/main/kotlin/com/faris/noor/actions/ShareAndMailBridge.kt`
  - `android/app/src/main/kotlin/com/faris/noor/widgets/WidgetStore.kt`
- **Highlights:**
  - Consolidated native 7-day Adhan recomputation on `AlarmStore` and native 7-day Azkar/Salawat recomputation on `ReminderBridge`; both auto-extend whenever fewer than 3 days remain on alarm trigger or unconditionally on boot/time/DST change.
  - `AdhanPlaybackService` acquires/abandons `AUDIOFOCUS_GAIN_TRANSIENT` (`USAGE_ALARM`) and stops safely without background `startService` crashes.
  - `WidgetStore` reads verified `flutter_assets/assets/data/azkar.json` directly on first access—zero hardcoded unverified religious text remains in Kotlin.
  - `ShareAndMailBridge` exposes `getMagneticDeclination` via `android.hardware.GeomagneticField`.

### Batch 2 — Qibla Accuracy/Declination, Lifecycle Sync, Home UX & Shared Utils (`BUG-03`, `BUG-06`, `BUG-14`, `BUG-15`)
- **Files created/updated:**
  - `lib/core/utils/arabic_utils.dart` *(new)*
  - `lib/core/platform/noor_actions_client.dart`
  - `lib/app.dart`
  - `lib/features/prayer/prayer_providers.dart`, `lib/features/prayer/prayer_times_service.dart`
  - `lib/features/extras/extras_models.dart`, `lib/features/extras/extras_providers.dart`, `lib/features/extras/reminders_bridge.dart`, `lib/features/extras/widget_bridge.dart`, `lib/features/extras/widgets_settings_screen.dart`, `lib/features/extras/qibla_screen.dart`, `lib/features/extras/sources_screen.dart`
  - `lib/features/home/home_screen.dart`
  - `lib/features/azkar/azkar_models.dart`, `lib/features/azkar/azkar_providers.dart`
  - `lib/features/quran/quran_models.dart`
- **Highlights:**
  - `QiblaScreen` corrects magnetic heading to True North with `GeomagneticField` declination, evaluates accuracy using `QiblaMath.classifyAccuracy`, triggers alignment haptics in the sensor listener instead of `build()`, and caches cardinal `TextPainter`s.
  - `NoorApp` syncs lock-screen `صلّيت ✓` logs on `AppLifecycleState.resumed` and syncs verified widget Azkar pools on startup.
  - `HomeScreen` switches to `liveClockProvider` only during the 5 transition minutes per day so the countdown never stalls on `00:00:00`.

### Batch 3 — Performance, RAM, Audio Hardening & Asset Cleanup (`BUG-10`, `BUG-11`, `BUG-12`, `BUG-13`)
- **Files updated/removed:**
  - `lib/features/quran/mushaf_font_service.dart`
  - `lib/features/quran/mushaf_page_reader.dart`, `lib/features/quran/verse_list_reader.dart`, `lib/features/audio/read_along_controls.dart`
  - `lib/features/quran/quran_repository.dart`
  - `lib/features/audio/audio_download_service.dart`, `lib/features/audio/noor_audio_handler.dart`
  - `pubspec.yaml`, `tool/sources.yaml`, `tool/build_data.dart`, `assets/data/MANIFEST.json`
  - Deleted unused `assets/fonts/SurahHeader.ttf` (`1.83 MB`) and `assets/fonts/UthmanicHafs.ttf` (`291 KB`) — **2.13 MB saved**.

---

## 3. Verification Results

| Check | Command | Result |
| :--- | :--- | :--- |
| **Strict Asset Integrity** | `dart run tool/build_data.dart --verify-only` | ✅ **Passed** — `11 assets match SHA-256 & byte lengths` (`quran.db`, `mushaf_layout.db` untouched) |
| **Dart / Flutter Static Analysis** | `flutter analyze` | ✅ **0 issues** (`3.6s`) |
| **Automated Test Suite** | `flutter test` | ✅ **55 / 55 passed** (`5s`) — includes 604 PNG header check, Mushaf 1441H highlight & tap hit-test checks, RTL swipe & direct Mushaf tap-to-Tafsir widget test, and 6,236-ayah strict harakat cross-check |
| **Native Android Kotlin Build** | `cd android && ./gradlew :app:compileDebugKotlin` | ✅ **BUILD SUCCESSFUL** (0 errors across all Kotlin bridges, receivers, services & widgets) |
| **Release APK** | `flutter build apk --release` | ✅ **Built `v1.1.2+7`** (`119.2 MB` / `114 MiB`) — 100% offline 604-page Mushaf, Skia OpenGL + `forceDarkAllowed=false`, ready for `adb install -r` |

---

## 4. Remaining User-Action Items (Require Private Credentials / Decisions)
1. **Release Signing Keystore (`BUG-01` final step):** Generate your release `.jks` keystore and add `android/key.properties` (`storeFile`, `storePassword`, `keyAlias`, `keyPassword`, already gitignored) before building the next public release APK.
2. **iOS Native Parity (Future Phase):** `ios/Runner/` remains a standard Flutter template until macOS/Xcode build setup.
