# Noor (نور) — Build & Progress Log (`PROGRESS.md`)

> **Purpose of this file:** Persistent engineering handoff log for any future AI model or developer continuing this project (whether in the next session or months later). Update this file after completing every phase.

---

## 1. Quick Context for Next AI / Future Session

- **Project Name:** Noor (`نور`) — placeholder name, easily changeable
- **Package / Bundle ID:** `com.faris.noor`
- **Workspace Root:** `/home/faris/Documents/islamic app/`
- **Primary Blueprint:** [implementation_plan.md](file:///home/faris/Documents/islamic%20app/implementation_plan.md) (visual PDF: [implementation_plan.pdf](file:///home/faris/Documents/islamic%20app/implementation_plan.pdf))
- **Platform Strategy:** Single Flutter codebase (`android` + `ios` generated), **Android first** on this Linux host, iOS-compatible Dart code for later Xcode/Codemagic builds.

### Non-Negotiable Rules (Read Before Making Changes)
1. **Never author or AI-generate religious text:** All Quran text, Tafsir al-Muyassar, and Azkar must be imported verbatim from authoritative sources and verified automatically (`tool/build_data.dart` + `assets/data/MANIFEST.json` SHA-256 checks in `flutter test`).
2. **Offline-first & zero backend:** Prayer times (`adhan` library, Egyptian General Authority of Survey default), Quran text/tafsir (`quran.db`), and Azkar (`azkar.json`) work 100% offline from minute one. Only reciter audio streams/downloads (`everyayah.com` & `mp3quran.net`) and first-open QPC Mushaf fonts need internet.
3. **Zero ads, analytics, or tracking SDKs:** Strictly ad-free, no user accounts in v1.0.
4. **Always scan local skills first (§8.1 of `implementation_plan.md`):** Before coding any phase, read the mapped skills inside `skill/` (e.g. `skill/*/SKILL.md` and `skill/mobile-design/*.md`). **Never** add `skill/` to `pubspec.yaml` `assets:` so it is excluded from compiled APKs.
5. **Never copy proprietary code/assets from third-party APKs:** All app code and assets must be original or properly licensed and attributed in the in-app **المصادر** (Sources) screen.

---

## 2. Phase Status Overview

| Phase | Scope | Status | Notes |
|---|---|---|---|
| **Phase 0** | Install Flutter SDK, Android SDK 36, scaffold project, verify toolchain & debug APK build | ✅ **Completed** (2026-11-20) | See §4 below |
| **Phase 1** | Core RTL Arabic theme (light/dark, emerald + gold), bundled UI fonts (`NotoSansArabic` + `Amiri`), `go_router` 4-tab navigation, Home skeleton | ✅ **Completed** (2026-11-20) | See §5 below |
| **Phase 2** | Offline prayer times (`adhan_dart`), Hijri (`hijri`), Kotlin `adhan/` module (`AlarmManager.setAlarmClock`, `AdhanPlaybackService`, `AdhanActivity`, `BootAndTimeReceiver`), Iqama/pre-adhan, Reminder Check screen, persistent chronometer countdown, unit/DST tests | ✅ **Completed** (2026-11-21) | Verified live on `emulator-5554` (100% / 6/6 checks green, 66 scheduled alarms) |
| **Phase 3** | Build-time data verification script (`tool/build_data.dart` + `MANIFEST.json`), verified Hisn al-Muslim `azkar.json` (133 chapters / 302 items), Azkar categories, search, favorites, daily reset & `PageView` card reader | ✅ **Completed** (2026-11-21) | See §5b & §6 below |
| **Phase 4** | Verified `quran.db` (Tanzil Uthmani + Simple Clean FTS5 + Tafsir al-Muyassar), QUL `SurahNames.ttf` / `SurahHeader.ttf` / `UthmanicHafs.ttf`, `mushaf_layout.db` (604-page 15-line QPC V2 + on-demand `p{page}.ttf` font caching), Verse-list reader, FTS5 search, Bookmarks, Home Continue Reading sync, wake-lock | ✅ **Completed** (2026-11-21) | See §8 below |
| **Phase 5** | Dual audio engine: §7.4.1 in-mushaf ayah read-along (`everyayah.com`, highlighting, auto page-turn, repeat, download-before-play) + §7.5 full-surah library (`mp3quran.net`, `just_audio` + `audio_service`, resumable offline downloads, mini player & full player) | ✅ **Completed** (2026-11-21) | See §9 below |
| **Phase 6** | Extras: Qibla compass (`flutter_compass` + `sensors_plus` flatness check), Tasbeeh counter, 99 Names, Prayer tracker, Azkar/Salawat reminders, Sources page | ✅ **Completed** (2026-11-21) | See §10 below |
| **Phase 7** | Full QA (`flutter analyze`, `flutter test`, `flutter build apk --release`, real-device ADB UI/RAM/FPS verification), custom Noor app icon, smooth page transitions, customizable Home Screen widgets, branded notifications, Sheikh/Hafiz review PDF | ✅ **Completed** (2026-11-21) | Release v1.0 verified on `M2101K7BG` (See §11 below) |

*(Note for planned v1.1 after v1.0 release: Ramadan update — Wird/Khatmah plan, Qiyam al-Layl via `SunnahTimes`, Taraweeh/Tahajjud tracker, Suhoor/Iftar countdown & Imsakiyah, plus optional free GitHub Pages `hijri_overrides.json` moon-sighting sync and Telegram channel announcement workflow.)*

---

## 3. Verified Environment & Toolchain Snapshot

All commands run on **Ubuntu 26.04.1 LTS (x86_64)** on 2026-11-20:

- **Flutter SDK:** `3.50.1` (channel `stable`, framework rev `ae9b586f34`) installed at `/home/faris/development/flutter`
  - Added to `~/.bashrc`: `export PATH="$HOME/development/flutter/bin:$PATH"`
- **Dart SDK:** `3.14.0` (bundled with Flutter)
- **Java JDK:** OpenJDK `21.0.13.1` (`/usr/bin/java`); Android Gradle wrapper uses Android Studio JBR (`/snap/android-studio/250/jbr`) with Gradle `9.5.0`, Kotlin `2.3.20`, Java 17 target compatibility (`JavaVersion.VERSION_17` / `JvmTarget.JVM_17`).
- **Android SDK:** `/home/faris/Android/Sdk`
  - **Platforms installed:** `android-35`, `android-36`, `android-37.0` (`compileSdk = 37` required by `permission_handler_android`)
  - **Build Tools installed:** `28.0.3`, `35.0.0`, `36.0.0`
  - **NDK installed:** `28.2.13676358`
  - **ADB:** `/home/faris/Android/Sdk/platform-tools/adb` (Note: `/usr/lib/android-sdk/platform-tools/adb` also exists on PATH; prefer `/home/faris/Android/Sdk/platform-tools/adb`)
  - **Licenses:** All Android SDK licenses accepted (`flutter doctor --android-licenses`).
- **Local Developer Skills (`skill/`):** 12 curated skill folders downloaded from `sickn33/agentic-awesome-skills`:
  - `flutter-expert`, `dart`, `android-dev`, `kotlin`, `mobile-developer`, `i18n-localization`, `mobile-design` (plus 12 sub-guides), `ui-ux-pro-max`, `material-design`, `android_ui_verification`, `mobile-security-coder`, `security-and-hardening`.

---

## 4. Phase 0 Log — Setup Flutter & Scaffold Project (✅ Completed 2026-11-20)

### What Was Done
1. **Installed Flutter SDK (`3.50.1` stable):**
   - Cloned `https://github.com/flutter/flutter.git` (`-b stable`) into `/home/faris/development/flutter`.
   - Added `/home/faris/development/flutter/bin` to `/home/faris/.bashrc`.
2. **Upgraded Android SDK to satisfy Flutter 3.50.1 requirements:**
   - Ran `sdkmanager "platforms;android-36" "build-tools;36.0.0" "build-tools;28.0.3"` and accepted Android SDK licenses.
   - `flutter doctor` confirmed `[✓] Flutter 3.50.1` and `[✓] Android toolchain (Android SDK version 36.0.0)`. (Chrome web & Linux C++/GTK desktop toolchains are intentionally absent because target is Android/iOS mobile.)
3. **Scaffolded the Flutter Project:**
   - Ran `flutter create --org com.faris --project-name noor --platforms=android,ios .` inside `/home/faris/Documents/islamic app/`.
   - Preserved existing project files (`implementation_plan.md`, `implementation_plan.pdf`, `skill/`).
   - Verified `pubspec.yaml` (`name: noor`, `version: 1.0.0+1`, `sdk: ^3.14.0`, `material_ui: ^1.1.0`, `cupertino_icons: ^1.0.8`) and `android/app/build.gradle.kts` (`namespace = "com.faris.noor"`, `applicationId = "com.faris.noor"`, `JavaVersion.VERSION_17`, `JvmTarget.JVM_17`).
4. **First Android Build & Gradle/NDK Cache Warmup:**
   - Ran `flutter build apk --debug`, which initialized Gradle `9.5.0`, downloaded Kotlin/Android dependencies into `~/.gradle`, installed NDK `28.2.13676358`, and compiled `build/app/outputs/flutter-apk/app-debug.apk`. Subsequent Android builds will be fast because caches are now local.

### Files Created / Modified in Phase 0
- Standard Flutter scaffold (75 files):
  - `pubspec.yaml`, `pubspec.lock`, `analysis_options.yaml`, `.gitignore`, `.metadata`, `README.md`, `noor.iml`
  - `lib/main.dart` (default Flutter counter template — to be replaced in Phase 1)
  - `test/widget_test.dart` (default smoke test — to be updated with Noor app tests in Phase 1+)
  - `android/` (Kotlin DSL Gradle setup for `com.faris.noor`, `MainActivity.kt`, `AndroidManifest.xml`, launcher icons/styles)
  - `ios/` (`Runner.xcodeproj`, `Runner.xcworkspace`, `AppDelegate.swift`, `SceneDelegate.swift`, `Info.plist`)
- Created `PROGRESS.md` (this file).

### Checks & Verification Results (Phase 0)
- `flutter doctor` → `[✓] Flutter (3.50.1)` and `[✓] Android toolchain (36.0.0)` passing.
- `flutter analyze` → `No issues found! (ran in 8.1s)`.
- `flutter test` → `All tests passed!` (1/1 default smoke test in `test/widget_test.dart`).
- `flutter build apk --debug` → `✓ Built build/app/outputs/flutter-apk/app-debug.apk` (151 MB debug APK).

---

## 5. Phase 1 Log — Core RTL Theme, Bundled Fonts, 4-Tab Router & Home Skeleton (✅ Completed 2026-11-20)

### What Was Done
1. **Virtual Android Phone (AVD) Created & Launched:**
   - Created `noor_pixel` (Pixel 7 profile, `system-images;android-35;google_apis;x86_64`, 1080×2400, KVM + GPU hardware acceleration) and launched it on `DISPLAY=:0` (`emulator-5554`).
   - Gradle also installed `CMake 3.22.1` into `/home/faris/Android/Sdk/cmake/3.22.1`.
2. **Added Phase 1 Dependencies (`pubspec.yaml`):**
   - `flutter_riverpod: ^3.5.0` (Riverpod 3 `Notifier` / `NotifierProvider` API)
   - `go_router: ^18.1.4` (`StatefulShellRoute.indexedStack`)
   - `shared_preferences: ^2.5.6`
   - `flutter_localizations` (from Flutter SDK)
   - **Important Flutter 3.50.1 Note for Next AI:** In Flutter `3.50.1`, `package:flutter/material.dart` is deprecated in favor of `package:material_ui/material_ui.dart`, and `GlobalMaterialLocalizations.delegates` (plural) from `package:material_ui/material_ui.dart` provides Material + Widgets + Cupertino Arabic localizations with zero analyzer warnings.
3. **Bundled Offline Arabic UI Font (`Tajawal`):**
   - Downloaded official SIL Open Font License (OFL) TTF weights (`Tajawal-Regular.ttf`, `Tajawal-Medium.ttf`, `Tajawal-Bold.ttf`, `Tajawal-ExtraBold.ttf`, plus `Tajawal-OFL.txt`) into `assets/fonts/` and registered `family: Tajawal` in `pubspec.yaml`. Zero runtime Google Fonts network calls.
4. **Built Core RTL Architecture & Theme System:**
   - `lib/core/l10n/app_strings.dart`: Centralized Arabic UI constants (`AppStrings`) — zero scattered hardcoded UI text.
   - `lib/core/theme/app_colors.dart` & `lib/core/theme/app_theme.dart`: Material 3 light & dark themes using Dark Emerald Green (`#0B3D2E` / `#125640`) + Warm Gold (`#C8A24B` / `#E7CE8A`), 48dp minimum touch targets, styled cards and navigation bar.
   - `lib/core/storage/theme_provider.dart`: `ThemeModeNotifier` persisted in `SharedPreferences` (`noor_theme_mode`: `light`, `dark`, `system`), pre-loaded in `main.dart` via `sharedPreferencesProvider.overrideWithValue(prefs)` for zero-flicker startup.
   - `lib/core/widgets/islamic_pattern_painter.dart`: Custom vector 8-point Islamic geometric star lattice painted on the hero card (`CustomPainter`).
   - `lib/core/widgets/app_shell.dart` & `lib/core/router.dart`: 4-tab RTL bottom navigation (**الرئيسية**, **القرآن**, **الأذكار**, **المزيد**) via `StatefulShellRoute.indexedStack`.
   - `lib/app.dart` & `lib/main.dart`: Forced `Locale('ar')`, `GlobalMaterialLocalizations.delegates`, and `Directionality(textDirection: TextDirection.rtl)`.
   - `android/app/src/main/AndroidManifest.xml`: Set `android:label="نور"` and `android:supportsRtl="true"`.
5. **Built Phase 1 Screens:**
   - `lib/features/home/home_screen.dart`: AppBar with mosque badge, location subtitle, Reminder Check warning-dot pill (`فحص التنبيهات`), and quick Light/Dark toggle; Next Prayer hero card with Hijri/Gregorian dates and tabular countdown; Today's 5 Prayers card with Iqama offsets and interactive `صلّيت` toggles; Continue Reading card; 6-item Quick Grid.
   - `lib/features/quran/quran_screen.dart`: Quran hub skeleton previewing Phase 4–5 modes (604-page Mushaf, Verse-list + Tafsir al-Muyassar, Reciters Audio Library).
   - `lib/features/azkar/azkar_screen.dart`: Azkar hub skeleton with 8 category cards previewing Phase 3.
   - `lib/features/more/more_screen.dart`: Working Light / Dark / System `SegmentedButton<ThemeMode>` + tools & settings list previewing Phases 2 & 6.

### Files Created / Modified in Phase 1
- Modified: `pubspec.yaml`, `pubspec.lock`, `android/app/src/main/AndroidManifest.xml`, `lib/main.dart`, `test/widget_test.dart`
- Created:
  - `assets/fonts/Tajawal-Regular.ttf`, `Tajawal-Medium.ttf`, `Tajawal-Bold.ttf`, `Tajawal-ExtraBold.ttf`, `Tajawal-OFL.txt`
  - `lib/app.dart`
  - `lib/core/l10n/app_strings.dart`
  - `lib/core/theme/app_colors.dart`
  - `lib/core/theme/app_theme.dart`
  - `lib/core/storage/theme_provider.dart`
  - `lib/core/widgets/app_shell.dart`
  - `lib/core/widgets/islamic_pattern_painter.dart`
  - `lib/core/router.dart`
  - `lib/features/home/home_screen.dart`
  - `lib/features/quran/quran_screen.dart`
  - `lib/features/azkar/azkar_screen.dart`
  - `lib/features/more/more_screen.dart`

### Checks & Verification Results (Phase 1)
- `flutter analyze` → `No issues found! (ran in 5.5s)` (0 errors, 0 warnings, 0 infos).
- `flutter test` → `00:01 +2: All tests passed!` (`Noor renders in Arabic RTL with 4 bottom tabs` & `Theme selection persists via SharedPreferences`).
- `flutter build apk --debug` + `adb -s emulator-5554 install -r` + `am start -n com.faris.noor/.MainActivity` → Installed and verified live on `emulator-5554` in both Light Mode and Dark Mode (screenshots verified).

---

## 6. Phase 2 Log — Offline Prayer Times, Hijri Calendar, Native Kotlin Lock-Screen Adhan/Iqama & Reminder Check (✅ Completed 2026-11-21)

### What Was Done
1. **Added Phase 2 Packages (`pubspec.yaml`):**
   - `adhan_dart: ^2.0.1` (Dart 3 compatible astronomical calculation + Qibla)
   - `hijri: ^3.0.1` (Umm al-Qura calendar + Arabic localization)
   - `timezone: ^0.11.2` (`Africa/Cairo` DST verification in unit tests)
   - `geolocator: ^14.1.2` (on-device GPS refresh + 25 km distance check)
   - `permission_handler: ^13.0.2` (required `compileSdk = 37` in `android/app/build.gradle.kts`; Android SDK Platform `android-37.0` installed automatically)
   - Added native Java dependency `com.batoulapps.adhan:adhan:1.2.1` in `android/app/build.gradle.kts` so Android native boot/time receivers recompute prayer times identically without starting Flutter.
2. **Bundled Offline City Coordinates & Licensed Adhan/Iqama Audio:**
   - Created `assets/data/cities.json` (50 Arabic/Islamic cities with Cairo + Egyptian governorates first) and registered in `pubspec.yaml`.
   - Bundled CC0 Wikimedia Commons Adhan audio (`android/app/src/main/res/raw/adhan_full.ogg`, `adhan_short.ogg`) and generated a clean 6s multi-strike chime (`iqama_chime.wav`).
3. **Built Pure Dart Prayer & Alarm Scheduling Layer (`lib/features/prayer/`):**
   - `prayer_models.dart`: `FardPrayer` (Fajr/Dhuhr/Asr/Maghrib/Isha with default Iqama offsets 20/15/15/10/15 min), `PrayerCalcMethod` (default Egyptian General Authority of Survey 19.5°/17.5°), `AsrMadhab`, `HighLatRuleOption`, `PrayerSettings` (with manual DST override `-1/0/+1h`, Hijri offset `-2..+2` days, per-prayer offsets & sound selectors), `ReminderDiagnosticStatus`.
   - `prayer_times_service.dart`: 100% offline UTC instant computation, Arabic Hijri & Gregorian formatting, tabular LTR countdown formatting, Qibla bearing.
   - `alarm_scheduler.dart`: Generates rolling 7-day schedules (`PRE_ADHAN`, `ADHAN`, `IQAMA`) ordered by UTC epoch ms with deterministic unique IDs.
   - `adhan_bridge.dart` & `prayer_providers.dart`: `MethodChannel('app/adhan')`, `PrayerSettingsNotifier`, `PrayedTrackerNotifier` (syncs lock-screen `صلّيت ✓` check-ins back to Flutter), `ReminderStatusNotifier`, GPS refresh (`> 25 km` message).
4. **Built Native Kotlin Lock-Screen Alarm Module (`android/app/src/main/kotlin/com/faris/noor/adhan/`):**
   - `AlarmStore.kt`: Persists scheduled events & settings in Android `SharedPreferences`, manages 3 notification channels (`noor_adhan_alarm_channel`, `noor_pre_adhan_channel`, `noor_countdown_channel`), schedules via `AlarmManager.setAlarmClock(...)`, and renders OS `Chronometer` countdown notification.
   - `AdhanBridge.kt`: Handles `schedule`, `cancelAll`, `checkStatus` (6 diagnostic points), `openSettings`, `triggerTestAlarm`, `stopPlayback`, `consumePrayedLogs`.
   - `AdhanAlarmReceiver.kt`: Dispatches `PRE_ADHAN` notifications or starts `AdhanPlaybackService`.
   - `AdhanPlaybackService.kt`: Foreground service (`foregroundServiceType="mediaPlayback"`) with `MediaPlayer` on `AudioAttributes.USAGE_ALARM`, partial `WakeLock` (4-min cap), Stop & `صلّيت ✓` notification actions, and `setFullScreenIntent` -> `AdhanActivity`.
   - `AdhanActivity.kt`: Lock-screen activity (`showWhenLocked`, `turnScreenOn`, RTL Arabic gradient UI, Stop, `صلّيت ✓`, volume-key stop, muted alarm stream warning).
   - `BootAndTimeReceiver.kt`: Listens for `BOOT_COMPLETED`, `QUICKBOOT_POWERON`, `TIME_SET`, `TIMEZONE_CHANGED`, `DATE_CHANGED`, `MY_PACKAGE_REPLACED` and recomputes 7-day alarms natively via `com.batoulapps.adhan`.
   - Wired all components & Play-compliant permissions (`SCHEDULE_EXACT_ALARM`, `USE_FULL_SCREEN_INTENT`, `FOREGROUND_SERVICE_MEDIA_PLAYBACK`, etc.) into `AndroidManifest.xml` and registered `AdhanBridge` in `MainActivity.kt`.
5. **Built Phase 2 UI & Wired Home:**
   - `home_screen.dart`: Live Next Prayer countdown, Hijri/Gregorian dates, sunrise, 5 daily prayer rows with Iqama delays & persistent `صلّيت` toggles, and green/red `فحص التنبيهات` status dot.
   - `prayer_times_screen.dart`: Day-by-day navigator (`< Today >`) showing Adhan, Iqama, Sunrise, Hijri date, and `صلّيت` check-ins.
   - `prayer_settings_screen.dart`: Offline city picker modal + GPS button, calculation method, madhab, manual DST override, Hijri offset, high-latitude rule, persistent countdown toggle, and per-prayer Adhan/Iqama/pre-adhan/±minute cards.
   - `reminder_check_screen.dart`: 6-point checklist with 1-tap `إصلاح` buttons, OEM battery guide (Xiaomi/Samsung/Oppo/Realme), and instant / 10-second locked-screen Adhan & Iqama test buttons.
   - Updated `router.dart` & `more_screen.dart`.

### Checks & Verification Results (Phase 2)
- **Automated (`test/prayer_times_test.dart`):** 8/8 tests passed (Cairo Jan 15 Egyptian times ±2m, Makkah Umm al-Qura Isha +90m, `Africa/Cairo` spring/fall DST transitions via `timezone`, Oslo June high-latitude safety, Qibla bearing Cairo ~136° / London ~119° ±1°, Hijri offset, 7-day 70-event scheduler + disabled prayer exclusion).
- **Live Emulator Verification (`emulator-5554`):** Installed & verified live; all 6 diagnostic checks granted and confirmed green (`جميع إعدادات الأذان والإقامة جاهزة ١٠٠٪`, 66 upcoming alarms scheduled, green dot on Home).

---

## 7. Phase 3 Log — Build-Time Content Integrity Pipeline & Complete Hisn al-Muslim Azkar (✅ Completed 2026-11-21)

### What Was Done
1. **Added Build Integrity Packages (`pubspec.yaml`):**
   - `crypto: ^3.0.8` (SHA-256 asset manifest locking & test verification)
   - `yaml: ^3.1.4` (dev dependency for `tool/sources.yaml`)
2. **Created Build-Time Verification & Manifest Pipeline (`tool/`):**
   - `tool/sources.yaml`: Records authoritative sources, licenses (`MIT` for `asellam/HisnElMuslim`, `SIL OFL 1.1` for `NotoSansArabic` and `Amiri`), and minimum validation counts.
  - **Typography upgrade (user visual feedback):** Replaced `Tajawal` with **`NotoSansArabic`** (UI) + **`Amiri`** (Azkar reading & Islamic texts) so the Lam-Alef (`لا`) ligature and full *tashkeel* render in traditional diagonal calligraphy rather than Tajawal's vertical `||` glyph.
   - `tool/build_data.dart`: Fetches *Hisn al-Muslim* verbatim over HTTPS, strips BOM/normalizes line endings, validates every chapter and item (`categories >= 130`, `items >= 300`, non-empty `text`, `count >= 1`, non-empty scholarly `reference`), adds diacritic-insensitive `searchText`/`searchTitle` fields for search without mutating verbatim Arabic text, validates `cities.json`, and generates `assets/data/MANIFEST.json` with SHA-256 digests and byte sizes for all 6 bundled assets.
   - Executed `dart run tool/build_data.dart` -> generated verified `assets/data/azkar.json` (**133 categories, 302 items, 0 missing references**) and `assets/data/MANIFEST.json`.
3. **Built Full Offline Azkar Experience (`lib/features/azkar/` + `ShareAndMailBridge`):**
   - `azkar_models.dart` & `azkar_repository.dart`: Typed `AzkarDataset`, `AzkarCategory`, `ZikrItem`, and `normalizeArabicForSearch` helper.
   - `azkar_providers.dart`: `AzkarProgressNotifier` (tracks daily remaining repeat counts in `SharedPreferences` keyed by `yyyy-MM-dd` with automatic midnight/new-day reset), `AzkarFavoritesNotifier`, and `AzkarFontSizeNotifier`.
   - `azkar_screen.dart`: Search across all 133 chapters & 302 azkar texts (diacritic-insensitive), daily completion banner, featured daily cards (Morning, Evening, Sleep, Waking up, After Prayer, etc.), full 133-chapter list, and Saved Favorites screen.
   - `zikr_reader_screen.dart`: RTL `PageView.builder` card deck with top progress bar, tap-to-decrement counters with `HapticFeedback`, automatic advance when count reaches 0, scholarly reference box (`التخريج والمصدر`), copy, Android native share, font size (`A+ / A-`), reset, and **"الإبلاغ عن خطأ"** (Report an error with exact category & item reference).
   - `ShareAndMailBridge.kt` & `lib/core/platform/noor_actions_client.dart`: Native Android share sheet (`Intent.ACTION_SEND`) + `mailto:` error reporter with clipboard fallback.

### Checks & Verification Results (Phase 3)
- `flutter analyze` → **No issues found** (`1.2s`).
- `flutter test` → **15/15 tests passed!**
  - `test/azkar_integrity_test.dart`: Verified SHA-256 & byte lengths of all 6 files in `assets/data/MANIFEST.json`, verified all 133 categories / 302 items have non-empty `text`, `count >= 1`, and non-empty `reference`, tested diacritic-insensitive search, tested `AzkarProgressNotifier` countdown + auto daily reset on date change, and tested `AzkarFavoritesNotifier`.
  - `test/prayer_times_test.dart` (8 tests) & `test/widget_test.dart` (2 tests).
- `flutter build apk --debug` + `adb install` on `emulator-5554` → Installed and verified live (`AzkarScreen` & `ZikrReaderScreen` screenshots checked).

---

## 8. Phase 4 Log — Quran, Tafsir al-Muyassar, FTS5 Search & 604-Page Madinah Mushaf (✅ Completed 2026-11-21)

### What Was Done
1. **Dependencies & Fonts (`pubspec.yaml` + `tool/`):**
   - Replaced obsolete `sqlite3_flutter_libs` (`0.6.0+eol`) with Dart Build Hooks-powered `sqlite3` (`^3.9.1`), plus `path_provider`, `path`, `http`, and `xml` (SQLite `3.54.1` with working FTS5).
   - Verified and bundled KFGQPC / QUL fonts (`UthmanicHafs.ttf`, `SurahNames.ttf` for `'surah001'..'surah114'` banners, `SurahHeader.ttf`) alongside `NotoSansArabic` and `Amiri` (`Amiri` used for clean Tanzil Unicode Uthmani display in Verse-list, Tafsir, Search, and Mushaf fallback).
   - Configured QUL MIT + KFGQPC / Tanzil CC-BY 3.0 attributions in `tool/sources.yaml`.
2. **Build-Time Quran & Mushaf Data Pipeline (`tool/quran_data_builder.dart` + `tool/build_data.dart`):**
   - Downloaded and verified Tanzil `quran-data.xml` (114 suras, 30 juzs, 240 hizb quarters, 604 pages, 15 sajdas), Tanzil Uthmani (`marks=true`, 6,236 ayahs), Tanzil Simple Clean (6,236 ayahs), and `ar.muyassar` (6,236 tafsir rows).
   - Cross-checked all **6,236 ayahs** and **6,236 Tafsir al-Muyassar entries** against `api.alquran.cloud/v1/quran/quran-uthmani` and `api.alquran.cloud/v1/quran/ar.muyassar` with consonantal skeleton verification (0 unverified mismatches across all 6,236 rows).
   - Generated `assets/data/quran.db` (**6.08 MB**, including `ayah_fts` FTS5 `unicode61` index over normalized `text_simple`).
   - Built `assets/data/mushaf_layout.db` (**4.89 MB**, 604 pages, **83,665 word/end tokens** from `api.quran.com/api/v4/verses/by_page/{1..604}` bucketed by authoritative QPC V2 `word.page_number` with monotonic `line_number` `1..15` per page).
   - Updated `assets/data/MANIFEST.json` (`schemaVersion: 2`) locking SHA-256 digests and exact byte sizes across all **11 bundled assets**.
3. **Quran Feature & Native Wake-Lock (`lib/features/quran/` + Android Bridge):**
   - `quran_models.dart` & `quran_repository.dart`: Asset-to-AppSupport copy-if-needed (atomic `.tmp` swap) + read-only `sqlite3` queries, `stripLeadingBasmala` display helper, diacritic-insensitive FTS5 prefix search, and Surah/Juz/Hizb/Mushaf token loaders.
   - `mushaf_font_service.dart`: On-demand downloader/cacher for per-page QPC V2 `p{page}.ttf` fonts (`static-cdn.tarteel.ai/qul/fonts/quran_fonts/v2/ttf/p{page}.ttf`) into `<appSupportDir>/mushaf_fonts/v2/`, registered dynamically via `FontLoader`, with silent adjacent-page prefetching, bulk 604-page download dialog, and graceful `Amiri` fallback when offline.
   - `quran_providers.dart`: `lastReadProvider` (synced across Mushaf & Verse-list modes with `suraName`), `quranBookmarksProvider`, `quranFontSizeProvider`, `mushafNightModeProvider`, and `keepScreenOnProvider` wired to `ShareAndMailBridge.kt` (`WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON`) & `MainActivity.kt`.
   - UI Screens: `quran_screen.dart` (Continue Reading hero card, Search entry, Bookmarks count, quick Page `1..604` jump, Surahs `114` / Juz `30` / Hizb `60` tabs), `mushaf_page_reader.dart` (604-page RTL `PageView` 15-line Madinah canvas + night parchment mode + slider + distraction-free tap), `verse_list_reader.dart` (`Amiri` cards, `A+/A-`, `SurahNames` cartouche, prev/next surah), `tafsir_sheet.dart` (Tafsir al-Muyassar + Bookmark + Play-from-here Phase 5 hook + Copy + Native Share + Report an Error), `search_screen.dart`, `bookmarks_screen.dart`, `quran_reader_screen.dart`, plus updated `router.dart` & live Home `ContinueReadingCard`.

### Checks & Verification Results (Phase 4)
- `dart run tool/build_data.dart` → **Passed** (`6,236` ayahs + `6,236` tafsir cross-checked, `604` Mushaf pages / `83,665` tokens built, `11` assets SHA-256 locked).
- `flutter analyze` → **No issues found** (`1.4s`).
- `flutter test` → **24/24 tests passed!**
  - `test/quran_integrity_test.dart` (7 tests): `MANIFEST.json` SHA-256 verification for DBs & fonts, exact `114` / `6,236` / `30` / `240` / `604` / `15` counts, 604-page `mushaf_layout.db` completeness & line range checks, strict harakat-by-harakat cross-check (`0` diacritic mismatches across all `6,236` ayahs between Tanzil `quran.db` & KFGQPC 1441H `mushaf_layout.db`), FTS5 search (`الله الصمد` -> `112:2`, `الحي القيوم` -> `2:255`) + Tafsir non-empty check + Basmala helper check (incl. Surahs 95 & 97 idgham shadda variant), `lastReadProvider` & `quranBookmarksProvider` persistence, `mushafPageFontProvider` offline safety, and independent `mushafNightModeProvider` light/dark toggle persistence.
  - `test/quran_widget_test.dart` (1 integration test): Opens Quran Index -> launches Mushaf Page 1 -> switches to Verse-list reader -> taps `آية ١` -> opens Tafsir al-Muyassar sheet -> saves bookmark.
  - `test/azkar_integrity_test.dart` (7), `test/prayer_times_test.dart` (8), `test/widget_test.dart` (2).
- `flutter build apk --debug` + live verification on `emulator-5554`: Installed & verified Home Continue Reading sync, Quran Index tabs, 604-page Madinah Mushaf with downloaded `p1.ttf`/`p2.ttf`/`p601.ttf`/`p604.ttf` glyphs, Tafsir al-Muyassar bottom sheet, FTS5 Search (`الله الصمد`), and Verse-List reader.

---

## 9. Phase 5 Log — Dual Quran Audio Engine: In-Mushaf Read-Along & Full-Surah Reciters Library (✅ Completed 2026-11-21)

### What Was Done
1. **Audio Dependencies, Curated Reciters & Android Media Service:**
   - Added `just_audio: ^0.10.6`, `audio_service: ^0.18.19`, `audio_session: ^0.2.4`, and `connectivity_plus: ^7.3.1` to `pubspec.yaml`.
   - Created and SHA-256 locked `assets/data/ayah_reciters.json` (**19 verified `everyayah.com` reciters** including Minshawy Murattal/Mujawwad/Teacher, Husary Murattal/Mujawwad/Muallim, Abdul Basit Murattal/Mujawwad, Mustafa Ismail, Al-Banna, Alafasy, Sudais, Shuraim, Maher Al-Muaiqly, Yasser Al-Dosari, Muhammad Ayyub, Muhammad Jibreel, Abu Bakr Al-Shatri, and Ahmed Al-Ajamy — **12 total assets** locked in `assets/data/MANIFEST.json`).
   - Updated `android/app/src/main/AndroidManifest.xml` (`com.ryanheise.audioservice.AudioService` with `foregroundServiceType="mediaPlayback"` + `MediaButtonReceiver`) and `MainActivity.kt` (`AudioServiceActivity`) for lock-screen and Bluetooth media controls, initialized cleanly in `lib/main.dart`.
2. **Core Audio Engine & Resumable Offline Downloader (`lib/features/audio/`):**
   - `audio_models.dart`: URL builders (`buildEveryAyahFileName`, `buildEveryAyahUrl`, `buildMp3QuranSurahUrl`), `expandAyahQueue` (`off`, `ayahTimesN`, `page`, `surah`, `customRange`), `resolveAutoTurnPage`, `AyahReciter`, `Mp3QuranReciter`/`Mp3QuranMoshaf` (riwayah bucketing), and `AudioPlayerSnapshot`.
   - `reciters_repository.dart`: Offline loader for `ayah_reciters.json` + HTTPS fetcher & local disk cache for the 244-reciter `mp3quran.net/api/v3/reciters?language=ar` catalog.
   - `audio_download_service.dart`: Resumable HTTP `Range` downloads (`audio/ayah/<reciter>/SSSAAA.mp3` & `audio/surah/<reciter>_<moshaf>/SSS.mp3`) with Wi-Fi-only guard, free disk space check, pause/resume/cancel, and per-surah / per-reciter storage deletion.
   - `noor_audio_handler.dart` & `audio_providers.dart`: Unified `BaseAudioHandler` using `just_audio` (`setAudioSources` with `preload: false` and `PlayerInterruptedException` handling) serving both §7.4.1 gapless ayah read-along (with "download before playing" mode) and §7.5 full-surah playback (speed `0.75x..1.5x`, repeat surah/playlist, sleep timer `15..60m`).
3. **In-Mushaf Integration & Reciters UI:**
   - `read_along_controls.dart`: Embedded `MushafReadAlongToolbar` inside `MushafPageReader` (Play/Pause, Stop, Reciter picker, Repeat config sheet, Download surah/whole-mushaf + download-before-play & Wi-Fi-only switches); wired active ayah gold highlighting & auto page-turn in `MushafPageReader`, live highlighting + play button in `VerseListReader`, and **"تلاوة من هنا"** in `tafsir_sheet.dart`.
   - `reciters_screen.dart` & `reciter_detail_screen.dart`: Searchable 244-reciter catalog with riwayah filter chips (`الكل`, `حفص`, `ورش`, `قالون`, `الدوري`, `المفضلة`), moshaf selector, whole-mushaf & single-surah download/pause/resume/delete.
   - `full_player_screen.dart` & `mini_audio_player.dart`: Full-screen dark-emerald/gold player + persistent mini player bar docked directly above the bottom navigation bar in `lib/core/widgets/app_shell.dart` + routes in `lib/core/router.dart` & entry chips in `lib/features/quran/quran_screen.dart`.

### Checks & Verification Results (Phase 5)
- `dart run tool/build_data.dart --offline` → **Passed** (`12` assets SHA-256 locked in `MANIFEST.json`).
- `flutter analyze` → **No issues found**.
- `flutter test` → **32/32 tests passed!**
  - `test/audio_engine_test.dart` (8 tests): EveryAyah & MP3Quran URL formatting, `expandAyahQueue` (`ayah×N`, `page`, `customRange`), `resolveAutoTurnPage`, `ayah_reciters.json` SHA-256 & 19-reciter integrity, `NoorAudioHandler` headless read-along + full-surah + speed/repeat/sleep timer lifecycle, `AudioDownloadService` layout/delete, and persisted audio preferences.
  - Existing suites: `quran_integrity_test.dart` (7), `quran_widget_test.dart` (1), `azkar_integrity_test.dart` (6), `prayer_times_test.dart` (8), `widget_test.dart` (2).
- `flutter build apk --debug` + live verification on `emulator-5554`: Verified active Android `MediaSessionService` playback (`PLAYING`), live ayah-by-ayah gold highlight advancing across Al-Fatihah with Sheikh Al-Minshawy, persistent `MiniAudioPlayer` bar, 244-reciter `mp3quran.net` catalog, and `FullPlayerScreen`.

---

## 10. Phase 6 Log — Extras: Qibla, Tasbeeh, 99 Names, Prayer Tracker, Azkar/Salawat Reminders & Sources (✅ Completed 2026-11-21)

### What Was Done
1. **Packages & Verified Offline Dataset:**
   - Added `flutter_compass: ^0.8.1` and `sensors_plus: ^7.1.1` to `pubspec.yaml`.
   - Imported and validated **99 Names of Allah** (`assets/data/names_of_allah.json`) from Dr. Sa'id bin Ali bin Wahf al-Qahtani's *Sharh Asma Allah al-Husna* (`rn0x/Names_Of_Allah_Json`, MIT) via `tool/sources.yaml` & `tool/build_data.dart` — **13 assets** now SHA-256 locked in `assets/data/MANIFEST.json`.
2. **Native Android Azkar & Salawat Reminder Scheduler (`android/app/src/main/kotlin/com/faris/noor/reminders/`):**
   - Created `ReminderBridge.kt` (`MethodChannel('app/reminders')`, `noor_azkar_reminders_channel`, exact/inexact `AlarmManager` 7-day scheduling, instant test notification) and `ReminderAlarmReceiver.kt`.
   - Wired into `MainActivity.kt`, `AndroidManifest.xml`, and `BootAndTimeReceiver.kt` (survives reboot & timezone/DST changes).
3. **Six Complete Phase 6 Screens (`lib/features/extras/`):**
   - `qibla_screen.dart`: Live magnetometer compass rose (`_QiblaCompassPainter`) with Arabic cardinals (`ش/ق/ج/غ`), gold Kaaba needle aligned to `PrayerTimesService.qiblaBearing`, Haversine distance to Makkah (`QiblaMath.distanceToMakkahKm`), live phone-flatness tilt meter via `sensors_plus` accelerometer, accuracy badge, figure-8 calibration dialog, and static bearing fallback when magnetometer is absent.
   - `tasbeeh_screen.dart`: Interactive circular bead counter with animated progress ring, 8 built-in authentic dhikr presets + add/delete custom dhikr dialog, target presets (`33`, `99`, `100`, custom), rounds counter, haptic & click sound toggles, and 7-day/all-time daily history sheet persisted in `SharedPreferences`.
   - `names_of_allah_screen.dart`: Searchable 2-column calligraphic `Amiri` grid of all 99 Names with diacritic-insensitive search and scholarly detail sheet showing concise meaning, Quranic verses, authentic Hadith references, Dr. Al-Qahtani's explanation, and Copy/Share actions.
   - `prayer_tracker_screen.dart`: Built atop `prayedTrackerProvider` (`SharedPreferences` + native lock-screen logs) with active consecutive 5/5 full-day streak, 7-day & 30-day completion metrics, today's 5-prayer check-in list, interactive 7-day matrix, and 30-day heat-grid.
   - `reminders_settings_screen.dart`: Configurable Morning Azkar (`Fajr + offset`), Evening Azkar (`Asr + offset`), Sleep Azkar (clock time picker), and periodic **"صلّ على النبي ﷺ"** every `N` hours within customizable quiet/active hours window, plus an instant test notification button.
   - `sources_screen.dart`: Full transparent §4 attribution page covering Tanzil 1.1, KFGQPC / QUL 1441H Mushaf & fonts, Tafsir al-Muyassar, Hisn al-Muslim, 99 Names of Allah, EveryAyah, MP3Quran, `adhan_dart`, Arabic fonts, privacy/no-ads pledge, open-source licenses viewer, and error report action.
4. **Full Navigation Wiring (Zero Placeholders Left):**
   - Registered `/extras/qibla`, `/extras/tasbeeh`, `/extras/names`, `/extras/tracker`, `/extras/reminders`, and `/extras/sources` in `lib/core/router.dart`.
   - Removed all remaining `"المرحلة ٦"` / `_showComingSoon` placeholders from `lib/features/more/more_screen.dart` and `lib/features/home/home_screen.dart` (Quick Grid now directly opens Mushaf, Azkar, Qibla, Tasbeeh, 99 Names, and Prayer Tracker).

### Checks & Verification Results (Phase 6)
- `dart run tool/build_data.dart --offline` → **Passed** (`99` Names validated, `13` assets SHA-256 locked in `MANIFEST.json`).
- `flutter analyze` → **No issues found** (`1.4s`).
- `flutter test` → **45/45 tests passed!**
  - `test/extras_test.dart` (13 new tests): 99 Names asset & SHA-256 verification, Cairo-to-Makkah Haversine distance (~1,286 km), Qibla angle wrapping & tilt math, `TasbeehNotifier` counting/rollover/custom phrases/persistence, `PrayerTrackerStats` streak & completion rates, `AzkarReminderScheduler` 7-day schedule generation, plus widget smoke tests for all 6 new screens.
  - Existing suites: `audio_engine_test.dart` (8), `quran_integrity_test.dart` (7), `quran_widget_test.dart` (1), `azkar_integrity_test.dart` (6), `prayer_times_test.dart` (8), `widget_test.dart` (2).
- `flutter build apk --debug` + live verification on `emulator-5554`: Installed and visually inspected Home QuickGrid, More screen, Qibla Compass (live magnetometer & accelerometer tilt working), Tasbeeh counter, 99 Names grid + scholarly detail sheet, Prayer Tracker, Reminders Settings, and Sources & Licenses.

---

## 11. Phase 7 Log — Final Polish, Animations, Widgets, Notifications, Full QA & Release v1.0 (✅ Completed 2026-11-21)

### What Was Done
1. **Original App Icon & Branded Notification Identity:**
   - Generated original emerald-and-gold Noor (`نور`) geometric 8-point star + crescent launcher icons across all 5 Android mipmap densities (`mipmap-mdpi` through `mipmap-xxxhdpi`), plus white monochrome mosque vector (`res/drawable/ic_noor_notif.xml`) used across all notification channels.
2. **Dual Adhan Notification Styles + Persistent Prayer Bar + Media Player Fix:**
   - Added `AdhanDisplayStyle` (`fullscreen` vs `banner`) in `PrayerSettings` & `PrayerSettingsScreen` with live visual preview and test/stop controls.
   - Built custom emerald-and-gold `RemoteViews` floating Adhan banner (`res/layout/notif_adhan_banner.xml`) on dedicated `noor_adhan_banner_v2` channel (`IMPORTANCE_HIGH`, vibration, `FOREGROUND_SERVICE_IMMEDIATE`) with `صلّيت ✓` and `إيقاف الأذان` buttons.
   - Upgraded persistent Prayer & Countdown notification (`res/layout/notif_prayer_bar.xml` on `noor_prayer_bar_v2`, `IMPORTANCE_DEFAULT` silent) showing next prayer + live ticking `Chronometer` + all 5 prayer times, protected by `CountdownRestorerReceiver` (`deleteIntent`) so Clear All never drops it while enabled.
   - Fixed Release APK R8 resource-shrinking bug in `audio_service` by adding `android/app/src/main/res/raw/keep.xml` (verified `media-session com.faris.noor` active with zero `IllegalArgumentException` crashes in release builds!).
   - Added Xiaomi/MIUI & OEM Auto-Start launcher (`openOemAutoStartSettings` in `AdhanBridge.kt`) and `onTaskRemoved` alarm safeguard in `AdhanPlaybackService.kt`.
3. **Customizable Native Android Home Screen Widgets (`android/app/src/main/kotlin/com/faris/noor/widgets/`):**
   - `NextPrayerWidgetProvider`: Live home-screen `Chronometer` countdown + next prayer + optional 5-prayer strip in Dark Emerald or Light Paper theme.
   - `DailyZikrWidgetProvider`: Auto time-of-day (Morning/Evening/Sleep) or user-chosen Azkar category from verified Hisn al-Muslim pools, with two `38dp` interactive buttons (`قرأت ✓ (count)` that tracks recitations and auto-advances, plus `التالي ↻`), and deep-link routing via `MainActivity` + `NoorApp` directly into that exact Azkar category inside Noor.
   - `WidgetsSettingsScreen` (`/extras/widgets`) with live previews, theme/category customization, and 1-tap `requestPinAppWidget`.
4. **RAM, Glitch, Mushaf Speed & Smooth Page Transitions:**
   - Added 9 new skills to `skill/` (8 from `sickn33/agentic-awesome-skills` + custom `skill/flutter-performance-ram/SKILL.md`).
   - Made large family/dataset providers `.autoDispose`, isolated 1Hz countdown into `_LiveCountdownText` with `minuteClockProvider` via Riverpod `.select`, fixed 3 Tasbeeh dialog controller leaks, added low-pass smooth compass interpolation + `RepaintBoundary` in Qibla, fixed instant live reciter switching in Mushaf read-along, enlarged Mushaf `A+` zoom line-height (`1.85–1.95`) for clean harakat, and accelerated Mushaf page turns (16× faster SQLite page query + 12-page LRU cache + `allowImplicitScrolling` + `RepaintBoundary` + debounced save).
   - Added snappy RTL-aware `CustomTransitionPage` transitions (`240ms`/`190ms`, `Curves.easeOutCubic`, reduced-motion safe) across all 19 routes in `lib/core/router.dart`, smooth branch crossfade across the 4 bottom tabs, and `AnimatedSize` on `MiniAudioPlayer`.
5. **Printable Sheikh/Hafiz Review PDF & Real-Device Screenshot Gallery:**
   - Generated printable Arabic RTL verification PDF at [docs/noor_religious_text_review.pdf](file:///home/faris/Documents/islamic%20app/docs/noor_religious_text_review.pdf) (`1.66 MB`) containing `MANIFEST.json` SHA-256 hashes, all 99 Names of Allah, and all 133 chapters / 302 Hisn al-Muslim Azkar with Hadith references.
   - Captured complete 23-screen real-device screenshot gallery in [screenshots/](file:///home/faris/Documents/islamic%20app/screenshots) directly from Xiaomi Redmi Note 10S (`M2101K7BG`).

### Final Verification & Release QA Results (Phase 7)
- `dart run tool/build_data.dart --offline` → **Passed** (`13` assets SHA-256 locked in `MANIFEST.json`).
- `flutter analyze` → **No issues found**.
- `flutter test` → **47/47 tests passed**.
- Zero ad/analytics/tracking SDKs confirmed across `pubspec.yaml`, `build.gradle.kts`, and `AndroidManifest.xml`.
- `flutter build apk --release` → **Succeeded** (`build/app/outputs/flutter-apk/app-release.apk`, `74.8 MB`).
- **Live Real-Device Profile (`M2101K7BG` after walking all 23 screens):**
  - Total PSS RAM: **`126.9 MB`** (`129,905 KB`, Java Heap `3.8 MB`)
  - Median Frame Time (50th percentile): **`8 ms`**
  - Media Session: **Active (`com.faris.noor/media-session`)**, zero `AudioService` exceptions.





