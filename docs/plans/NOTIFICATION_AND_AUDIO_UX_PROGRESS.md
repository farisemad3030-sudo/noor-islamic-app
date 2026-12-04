# Noor (`نور`) — Notification, Adhan & Audio UX Upgrade Progress

> **Completed:** 2026-12-04 · **Status:** ✅ All 6 items implemented, verified & installed (`KFBQPRP7IFZT4H9H`)

---

## Scope & Checklist

| # | Area | Implementation Summary | Files | Status |
| :---: | :--- | :--- | :--- | :---: |
| **1** | **Skills & Hygiene** | Fetched 6 relevant skills (`flutter-expert`, `android-dev`, `kotlin`, `mobile-design`, `ux-audit`, `verification-before-completion`) from `sickn33/agentic-awesome-skills` into `skills/` and ignored `skills/` in `.gitignore`. | `skills/`, `.gitignore` | ✅ Done |
| **2** | **Adhan Silent / Lecture Mode** | Added 3-mode `AdhanAudioMode` (`respectSilent` default, `fajrAlarmOnly`, `alwaysAlarm`) across Flutter & Kotlin. When respecting silent mode, checks `ringerMode`, `STREAM_NOTIFICATION` volume, and DND (`currentInterruptionFilter`); plays on `USAGE_NOTIFICATION` when audible, or posts a quiet single notification with zero sound & detaches service when silent/DND. Removed forced `setBypassDnd(true)` on banner channel (`noor_adhan_banner_v3`). | `lib/features/prayer/prayer_models.dart`, `lib/features/prayer/adhan_bridge.dart`, `lib/features/prayer/prayer_settings_screen.dart`, `android/.../adhan/AdhanPlaybackService.kt`, `android/.../adhan/AlarmStore.kt`, `android/.../adhan/AdhanBridge.kt` | ✅ Done |
| **3** | **Single Adhan Notification (Fix Duplicate)** | Removed duplicate `NOTIF_ID_BANNER` (`9003`) post in `AdhanPlaybackService.kt`; unified on single `NOTIF_ID_PLAYBACK` (`9001`) with `setDeleteIntent(stopPi)` so swiping immediately stops audio playback. | `android/.../adhan/AdhanPlaybackService.kt` | ✅ Done |
| **4** | **Standard Unclipped Banner Actions** | Replaced cramped custom `RemoteViews` (`notif_adhan_banner.xml`) with Android's standard notification layout & full-size system action buttons (`إيقاف الأذان` first, then `صلّيت ✓`). | `android/.../adhan/AdhanPlaybackService.kt` | ✅ Done |
| **5** | **Apply Adhan Sound to All Prayers** | Added `uniformAdhanSound` + `withAllPrayersAdhanSound(...)` in `PrayerSettings` and a 1-tap `SegmentedButton` (`الأذان الكامل` / `الأذان المختصر`) in `PrayerSettingsScreen` applying to all 5 prayers immediately while preserving per-prayer overrides. | `lib/features/prayer/prayer_models.dart`, `lib/features/prayer/prayer_settings_screen.dart` | ✅ Done |
| **6** | **Reciter Surah Search Bar** | Added an Arabic-normalized search field in `ReciterDetailScreen` supporting Surah name (hamza/diacritic insensitive), English transliteration, and Western/Arabic-Indic Surah numbers (`18` / `١٨`) with instant clear & empty-state UI. | `lib/features/audio/reciter_detail_screen.dart` | ✅ Done |

---

## Verification Results

- [x] `flutter analyze` — **0 issues** (`2.5s`)
- [x] `flutter test` — **72 / 72 passed** (including `AdhanAudioMode` persistence & `withAllPrayersAdhanSound` bulk tests)
- [x] `cd android && ./gradlew :app:compileDebugKotlin` — **BUILD SUCCESSFUL** (`4s`)
- [x] `flutter build apk --release --target-platform android-arm64` — **Built `75.5 MB` & installed on `KFBQPRP7IFZT4H9H` (`Success`)**
