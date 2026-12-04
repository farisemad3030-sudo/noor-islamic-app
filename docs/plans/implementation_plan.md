# Islamic App (Flutter) — Detailed Implementation Plan

## 1. Goal

Build an **ad-free, Arabic-only (RTL)** Islamic app with:

1. **Prayer times + alarms:** the **full adhan** plays at prayer time (even when the screen is locked), followed by an **iqama** alert after a configurable delay for each prayer.
2. **Azkar for every occasion:** morning, evening, sleep, waking up, after prayer, mosque, home, travel, and more. Each one shows its source and repeat count.
3. **The complete Quran:**
   - Offline Uthmani text and a Madinah-mushaf page view.
   - Tafsir al-Muyassar.
   - A multi-reciter audio player with background playback and offline downloads.
4. **Extras:**
   - Qibla compass.
   - Tasbeeh counter.
   - 99 Names of Allah.
   - Prayer tracker.
   - Azkar and salawat reminders.
   - Hijri date.
   - Pre-adhan alert.

**Platform strategy:** One Flutter codebase. **Android first:** we build and test it on this Linux machine, where the Android SDK and Java 21 are already installed. iOS-ready code comes later (see §10).

**Guiding principles (from our discussion):**
- **Never author religious text.** All Quran, tafsir, and azkar text is imported verbatim from authoritative sources and verified automatically.
- **Offline-first.** Only reciter audio needs the internet. There's no backend of our own, so hosting costs nothing.
- **No ads, analytics, or tracking SDKs.**

---

## 2. Decisions (defaults — tell me if you want any changed)

> [!IMPORTANT]
> These are the recommendations you haven't objected to so far. I'll implement them as listed unless you tell me otherwise.

| Topic | Decision |
|---|---|
| Framework | Flutter (Dart). Small native **Kotlin** layer for alarms. |
| UI language | Arabic only, RTL. |
| Prayer calculation | Offline astronomical calculation using the `adhan` package. Default method **Egyptian General Authority of Survey** (Fajr 19.5°, Isha 17.5°), Shafi Asr. User can change the method. |
| Mushaf view | **Rendered from text with official KFGQPC page fonts + 604-page layout data** (like WeMuslim). No 100+ MB images. A verse-list (text) mode too. |
| Tafsir | **Al-Tafsir al-Muyassar** (King Fahd Complex), bundled offline. |
| Audio | **mp3quran.net** streaming + per-surah / full-mushaf download. |
| Hijri date | Yes, Umm al-Qura with a ±2 day manual adjustment (Egypt follows moon sighting). |
| Pre-adhan alert | Yes, optional per prayer (default off, 10 min). |
| Theme | Dark green + gold, light/dark mode. Working name **"نور"**. Placeholder, change any time. |

---

## 3. Lessons from the WeMuslim analysis

Full report: [wemuslim_analysis.md](file:///home/faris/.gemini/antigravity/brain/57a6e616-eaac-4c22-83ac-cd1294c1cf67/wemuslim_analysis.md)

| WeMuslim does | What we do |
|---|---|
| Native Kotlin. Adhan: `AlarmManager` → receiver → foreground service → `AdhanActivity` shown over the lock screen | Same mechanism in a **small Kotlin module**. The UI is in Flutter. |
| Prayer times **fetched from its own server** (`athan360.com`); needs internet the first time | **100% on-device calculation.** No server, works offline from minute one. |
| **No iqama alarm** | ✅ Iqama per prayer (extra feature) |
| **No tafsir** | ✅ Tafsir al-Muyassar |
| Mushaf = KFGQPC fonts rendered as pages (not images) | ✅ Same approach |
| "Prayer Reminder Check" diagnostic screen | ✅ We copy the *idea*, written with our own code |
| Countdown in a persistent notification (native `Chronometer`) | ✅ Same idea via `flutter_local_notifications` chronometer |
| ~15 ad/tracking SDKs (AdMob, Pangle, AppsFlyer, Facebook…) | ❌ None |

---

## 4. Data Sources — what we use, where it comes from, how we get it

> [!IMPORTANT]
> Nothing here is called at runtime except reciter audio (and the reciter list). Everything else is downloaded **once at build time** by a script in `tool/`. The script verifies it and bundles it into `assets/`. Each file's SHA-256 is recorded in `assets/data/MANIFEST.json`, so any accidental change fails the tests.

| # | Data | Source (authority) | Where / how we fetch it | Format in app |
|---|---|---|---|---|
| 1 | **Quran text (Uthmani, Hafs)** | **Tanzil.net**, a verified digitization of the King Fahd Complex mushaf | https://tanzil.net/download/ → *Uthmani*, *Text (with aya numbers)*, *with pause marks*. Downloaded manually once or by script; keep Tanzil's license header as required. | `quran.db` (SQLite), table `ayah(sura, aya, text_uthmani, text_simple, page, juz, hizb)` |
| 2 | **Simple (imla'i) text for search** | Tanzil.net *Simple Clean* | Same download page | Column `text_simple` + FTS5 search index |
| 3 | **Quran metadata** (surah names, Makki/Madani, juz/hizb/page starts) | Tanzil `quran-data` metadata | https://tanzil.net/docs/quran_metadata | Tables `sura`, `juz`, `hizb`, `page` |
| 4 | **Cross-check copy of the text** | AlQuran.cloud API | `GET https://api.alquran.cloud/v1/quran/quran-uthmani` (only during the build) | Not shipped. The script compares it with #1 to make sure every one of the 6236 ayahs matches. |
| 5 | **Tafsir al-Muyassar** | King Fahd Complex (via Tanzil) | https://tanzil.net/trans/ → `ar.muyassar`. Cross-check: `GET https://api.alquran.cloud/v1/quran/ar.muyassar` | Table `tafsir(sura, aya, text)` |
| 6 | **Quran font (verse-list mode)** | **KFGQPC Uthmanic Script HAFS** (King Fahd Complex) | https://fonts.qurancomplex.gov.sa (official download) | `assets/fonts/UthmanicHafs.ttf` |
| 7 | **Mushaf page layout + page fonts** (exact Madinah 604-page / 15-line layout) | QPC V1 / V2 page fonts (King Fahd Complex glyphs) + layout DB from **Quranic Universal Library (QUL, Tarteel)** | https://qul.tarteel.ai/resources/mushaf-layout and https://qul.tarteel.ai/resources/font. Check each resource's license during Phase 4. | `mushaf_layout.db` (page → lines → word glyph codes). The 604 page fonts are **downloaded on first open** (~30–40 MB) and cached. |
| 8 | **Surah name calligraphy** | QUL "surah names" font | QUL fonts page | `assets/fonts/SurahNames.ttf` |
| 9 | **Reciters list + audio** | **mp3quran.net**, free and widely used | `GET https://mp3quran.net/api/v3/reciters?language=ar` returns `reciters[].moshaf[]{server, surah_list, moshaf_type}`. Audio URL = `server + sura.padLeft(3,'0') + '.mp3'`, e.g. `…/001.mp3`. Surah names: `GET https://mp3quran.net/api/v3/suwar?language=ar` | Cached JSON (refreshed weekly) + MP3s streamed or downloaded to app storage |
| 10 | **Azkar** | **Hisn al-Muslim** (Sa'id al-Qahtani) | Hisn Muslim JSON (`hisnmuslim.com` API, Arabic). If it isn't available, a well-known open dataset. Each item keeps its **reference** (Bukhari, Muslim, …). Hadith gradings can be spot-checked on **dorar.net**. | `assets/data/azkar.json` |
| 11 | **99 Names of Allah** | Hadith of al-Tirmidhi (standard list) | Same open azkar dataset or a standard reference list, with meanings | `assets/data/asma_husna.json` |
| 12 | **Prayer times** | Astronomical calculation | `adhan` Dart package (port of the well-known batoulapps Adhan library) | Computed on-device, never stored as fixed times |
| 13 | **Hijri calendar** | Umm al-Qura tables | `hijri` Dart package + user offset | Computed |
| 14 | **Qibla direction** | Great-circle bearing to the Kaaba (21.4225° N, 39.8262° E) | `adhan` → `Qibla(coordinates).direction` | Computed |
| 15 | **Adhan & iqama audio** | Recordings with a clear license or permission | **Open item:** I'll propose 3–4 options with license info in Phase 2, or you provide recordings you like. | `android/app/src/main/res/raw/*.mp3` (native layer needs them there) |
| 16 | **Cities for manual location** | GeoNames cities (CC-BY) | `cities15000` subset, Arabic names for Egypt + major Muslim cities | `assets/data/cities.json` |

> [!WARNING]
> **Licenses:** Tanzil text is free to use and redistribute **unmodified, with attribution**. mp3quran.net is free to use. KFGQPC fonts are free to use with attribution. QUL resource licenses vary per resource, and I'll confirm each one before bundling it. All attributions go in an in-app **"المصادر"** (Sources) page.

---

## 5. Content Integrity ("ضمان صحة المحتوى")

```mermaid
flowchart LR
    A["Download from Tanzil / Hisn al-Muslim"] --> B["tool/build_data.dart"]
    X["Cross-check: AlQuran.cloud"] --> B
    B --> C{"Checks pass?"}
    C -- No --> F["Build fails, nothing bundled"]
    C -- Yes --> D["Write quran.db, azkar.json + SHA-256 to MANIFEST.json"]
    D --> E["flutter test re-verifies hashes and counts on every run"]
```

**Automated checks** (run by the data script and by `flutter test`):
- **Quran:**
  - Exactly **114 surahs** and **6236 ayahs**.
  - Per-surah ayah counts match Tanzil metadata (e.g. Al-Baqarah = 286).
  - **Every ayah is identical** between Tanzil and the AlQuran.cloud cross-check, after Unicode NFC normalization.
  - The page/juz/hizb boundaries are complete and in order (pages 1–604, juz 1–30).
- **Tafsir:** 6236 entries, none empty.
- **Azkar:** every item has a non-empty `text`, `count ≥ 1`, and a non-empty `reference`.
- **Hashes:** the SHA-256 of every asset matches `MANIFEST.json`.

**Process safeguards:**
- No religious text is typed by hand or generated by AI. The code only *reads* imported files.
- A **"الإبلاغ عن خطأ"** (Report an error) button on every ayah, tafsir, and zikr. It opens an email or form with the exact reference.
- I'll generate an **azkar review PDF** so a sheikh or hafiz can review it before you publish.
- Before publishing in Egypt, consider asking **Al-Azhar's Islamic Research Academy** for a review. Whether that's required for apps is unconfirmed, so ask them directly.

---

## 6. Architecture

```mermaid
flowchart TD
    subgraph Flutter["Flutter / Dart"]
        UI["Screens (Arabic RTL)"] --> RP["Riverpod providers"]
        RP --> PS["PrayerTimesService (adhan)"]
        RP --> SCH["AlarmScheduler"]
        RP --> QR["QuranRepository (drift / SQLite)"]
        RP --> AZ["AzkarRepository (JSON)"]
        RP --> AU["QuranAudioHandler (just_audio + audio_service)"]
        RP --> DL["DownloadManager (background_downloader)"]
        RP --> QB["QiblaService (flutter_compass + adhan)"]
        RP --> ST["Settings (shared_preferences)"]
    end
    SCH -- "MethodChannel 'app/adhan'" --> K
    subgraph Native["Android native (Kotlin)"]
        K["AdhanBridge"] --> AM["AlarmManager.setAlarmClock"]
        AM --> RCV["AdhanAlarmReceiver"]
        RCV --> SVC["AdhanPlaybackService (foreground, mediaPlayback)"]
        SVC --> ACT["AdhanActivity (over lock screen)"]
        BOOT["BootAndTimeReceiver"] --> K
    end
    AU --> MP3["mp3quran.net"]
    DL --> FS[("App storage: audio + mushaf fonts")]
    QR --> DB[("quran.db / mushaf_layout.db")]
```

### Packages

| Purpose | Package |
|---|---|
| State / DI | `flutter_riverpod` |
| Navigation | `go_router` |
| Prayer times, qibla | `adhan` |
| Hijri | `hijri` |
| Timezone-correct tests | `timezone` |
| Location | `geolocator`, `geocoding` |
| Permissions | `permission_handler` |
| Local DB (Quran + FTS5 search, bookmarks, tracker) | `drift` + `sqlite3_flutter_libs` |
| Settings | `shared_preferences` |
| Notifications (azkar reminders, countdown, pre-adhan, iqama) | `flutter_local_notifications` |
| Background reschedule (daily) | `workmanager` |
| Audio player | `just_audio` + `audio_service` (Media3/ExoPlayer, lock-screen controls) |
| Downloads | `background_downloader` |
| Compass / sensors | `flutter_compass`, `sensors_plus` |
| Haptics | `vibration` (+ `HapticFeedback`) |
| Fonts (UI) | Bundled **Tajawal** / **Cairo** (no runtime Google Fonts fetch) |

---

## 7. Proposed Changes (project layout)

Project is created in the workspace root: `/home/faris/Documents/islamic app/` (package `com.faris.noor`).

```
islamic app/
├── pubspec.yaml
├── skill/                       # [DEV/AGENT ONLY] local skills (not bundled in APK; see §8.1)
│   ├── flutter-expert/  dart/  android-dev/  kotlin/  mobile-developer/  i18n-localization/
│   └── mobile-design/  ui-ux-pro-max/  material-design/  android_ui_verification/  mobile-security-coder/  security-and-hardening/
├── tool/
│   ├── build_data.dart          # download + verify + generate assets (§4, §5)
│   └── sources.yaml             # URLs + expected counts
├── assets/
│   ├── data/  quran.db, mushaf_layout.db, azkar.json, asma_husna.json, cities.json, MANIFEST.json
│   └── fonts/ UthmanicHafs.ttf, SurahNames.ttf, Tajawal-*.ttf
├── lib/
│   ├── main.dart, app.dart
│   ├── core/  theme/, router.dart, l10n (ar strings), storage/, widgets/
│   └── features/
│       ├── home/          home_screen.dart
│       ├── prayer/        prayer_times_service.dart, alarm_scheduler.dart, adhan_bridge.dart,
│       │                  prayer_times_screen.dart, prayer_settings_screen.dart, reminder_check_screen.dart
│       ├── azkar/         azkar_repository.dart, azkar_categories_screen.dart, zikr_reader_screen.dart
│       ├── quran/         quran_repository.dart, index_screen.dart, verse_list_reader.dart,
│       │                  mushaf_page_reader.dart, tafsir_sheet.dart, bookmarks.dart, search_screen.dart
│       ├── quran_audio/   reciters_repository.dart, audio_handler.dart, player_screen.dart,
│       │                  mini_player.dart, downloads_screen.dart
│       ├── qibla/  tasbeeh/  names/  tracker/  reminders/  settings/  sources_page/
├── android/app/src/main/
│   ├── AndroidManifest.xml      # [MODIFY] permissions, receivers, services, activity
│   ├── kotlin/com/faris/noor/adhan/
│   │   ├── AdhanBridge.kt  AdhanAlarmReceiver.kt  AdhanPlaybackService.kt
│   │   ├── AdhanActivity.kt  BootAndTimeReceiver.kt  AlarmStore.kt
│   └── res/raw/  adhan_*.mp3, iqama_*.mp3
└── test/  (see §9)
```

---

### 7.1 Prayer times, adhan & iqama (core feature)

#### [NEW] `prayer_times_service.dart`
```dart
PrayerTimes compute(DateTime day, Coordinates c, PrayerSettings s) {
  final params = s.method.getParameters()
    ..madhab = s.madhab
    ..highLatitudeRule = s.highLatRule
    ..adjustments = s.minuteAdjustments; // per-prayer manual offsets
  return PrayerTimes(c, DateComponents.from(day), params); // results are UTC instants
}
```

#### [NEW] `alarm_scheduler.dart`
Builds the list of events for the next **7 days**:
- `ADHAN` at each prayer time.
- `IQAMA` at the adhan + `iqamaOffset[prayer]`. Defaults: Fajr 20, Dhuhr 15, Asr 15, Maghrib 10, Isha 15 min.
- `PRE_ADHAN`, if enabled.

It sends the list to Kotlin as **absolute epoch milliseconds (UTC)**:
```dart
await _channel.invokeMethod('schedule', events.map((e) => {
  'id': e.id, 'type': e.type.name, 'prayer': e.prayer.name,
  'epochMs': e.time.millisecondsSinceEpoch, 'sound': e.soundId,
}).toList());
```

#### [NEW] Kotlin module `adhan/`
- **`AdhanBridge.kt`:** a MethodChannel with `schedule`, `cancelAll`, `checkStatus` (notifications, exact alarms, full-screen intent, battery optimization, volume, DND) and `openSettings(which)`.
- **`AlarmStore.kt`:** persists scheduled events (SharedPreferences JSON), so they can be restored without Flutter running.
- **Scheduling:** each event uses `AlarmManager.setAlarmClock(...)`, the most reliable API (exempt from Doze). If exact alarms aren't granted, it falls back to `setExactAndAllowWhileIdle` and flags it in the Reminder Check screen.
- **`AdhanAlarmReceiver.kt`:** starts `AdhanPlaybackService` (adhan and iqama) or posts a simple notification (pre-adhan).
- **`AdhanPlaybackService.kt`:** a foreground service of type `mediaPlayback`.
  - Plays the **full** recording with `MediaPlayer` (`USAGE_ALARM`) and holds a wake lock.
  - Posts a notification with **إيقاف** (Stop) and a `setFullScreenIntent` → `AdhanActivity`.
  - Stops itself when playback finishes or on Stop. Volume-down also stops it.
- **`AdhanActivity.kt`:** `setShowWhenLocked(true)`, `setTurnScreenOn(true)`.
  - Shows the prayer name and time, Stop, "صلّيت" (logs the prayer in the tracker), and a muted-volume warning.
- **`BootAndTimeReceiver.kt`:** listens for `BOOT_COMPLETED`, `TIME_SET`, `TIMEZONE_CHANGED`, `DATE_CHANGED` and `MY_PACKAGE_REPLACED`.
  - It recomputes the times **natively**: a small Kotlin port of the calculation using the `com.batoulapps.adhan` Java library, with the same algorithm as the Dart side.
  - Then it reschedules, so alarms survive even if the app is never opened.

#### [MODIFY] `AndroidManifest.xml`
```xml
<uses-permission android:name="android.permission.POST_NOTIFICATIONS"/>
<uses-permission android:name="android.permission.SCHEDULE_EXACT_ALARM"/>
<uses-permission android:name="android.permission.USE_FULL_SCREEN_INTENT"/>
<uses-permission android:name="android.permission.FOREGROUND_SERVICE"/>
<uses-permission android:name="android.permission.FOREGROUND_SERVICE_MEDIA_PLAYBACK"/>
<uses-permission android:name="android.permission.RECEIVE_BOOT_COMPLETED"/>
<uses-permission android:name="android.permission.WAKE_LOCK"/>
<uses-permission android:name="android.permission.REQUEST_IGNORE_BATTERY_OPTIMIZATIONS"/>
<uses-permission android:name="android.permission.ACCESS_COARSE_LOCATION"/>
<uses-permission android:name="android.permission.ACCESS_FINE_LOCATION"/>
<uses-permission android:name="android.permission.INTERNET"/>
```
> [!WARNING]
> **Google Play policy:**
> - `USE_EXACT_ALARM` (auto-granted) is restricted to alarm-clock-type apps. We use `SCHEDULE_EXACT_ALARM`, which the user grants once in the onboarding / Reminder Check screen. That's safe for Play review.
> - On Android 14+, `USE_FULL_SCREEN_INTENT` may also need the user to approve it. If it's denied, the adhan still plays **in full** from the notification; only the full-screen page is skipped.

#### [NEW] `reminder_check_screen.dart` (idea from WeMuslim)
A checklist with a "Fix" button for each item:
1. Location set.
2. Notifications allowed.
3. Exact alarms allowed.
4. Full-screen page allowed.
5. Battery optimization disabled. This is critical on Xiaomi, Oppo, Realme, and Samsung, and the screen shows brand-specific instructions.
6. Alarm volume above 0 and not blocked by DND.

A red dot appears on Home if anything fails.

#### [NEW] Persistent countdown notification (optional toggle)
Shows the next prayer with `usesChronometer: true, chronometerCountDown: true` and `when: nextPrayerEpoch`. The OS renders the countdown, so it costs no battery. It has quick actions for **الأذكار** (Azkar) and **القبلة** (Qibla), and updates only when a prayer passes.

#### [NEW] Screens
- **`prayer_times_screen.dart`:** today's times, a next-prayer countdown, Hijri and Gregorian dates, and day navigation.
- **`prayer_settings_screen.dart`, per prayer:**
  - Adhan on/off and the muezzin.
  - Iqama on/off and its offset.
  - Pre-adhan alert, and a ± minute adjustment.
- **`prayer_settings_screen.dart`, global settings:**
  - Calculation method and madhab.
  - High-latitude rule.
  - **DST override (+1 / 0 / −1 h)**.
  - Location (GPS / city search).

---

### 7.2 How times stay correct: daily updates, DST, travel

**The key idea:** times are never stored as fixed clock values. They're **recomputed from location + date**, as **UTC instants**, and shown in the phone's local timezone (`Africa/Cairo`). The prayer moment itself is astronomical and is not affected by DST. Only its displayed clock time changes, and the phone's OS timezone database (updated through Google Play system updates) handles that.

| Trigger | Action |
|---|---|
| App opened / resumed | Recompute and reschedule the 7-day window |
| `workmanager` daily job (~00:30) | Recompute and reschedule (extends the window) |
| `TIME_SET`, `TIMEZONE_CHANGED`, `DATE_CHANGED` (DST switch, manual change) | Native receiver reschedules immediately |
| `BOOT_COMPLETED`, app update | Native receiver reschedules |
| Location changed > 25 km (checked on app open / daily job) | Recompute + "المواقيت اتحدثت حسب موقعك الجديد" (times updated for your new location) |
| Government changes DST suddenly before the OS update arrives | User sets **DST override** in settings |
| Local mosque differs by 1–2 min | Per-prayer **± minute adjustment** |
| Adhan time changes | Iqama is derived from it, so it moves automatically |

---

### 7.3 Azkar
- **`azkar.json`** schema: `{id, category, items:[{id, text, count, reference, fadl?}]}`.
- **Categories screen:** morning, evening, sleep, waking up, after prayer, wudu, mosque, home, eating, travel, distress, and general duas.
- **Zikr reader:**
  - A `PageView` card deck. Tapping counts down and fires a haptic; reaching 0 auto-advances.
  - A progress bar, the reference shown under each zikr, and favorites, copy, share, and font size.
  - Progress resets daily.

### 7.4 Quran
- **Index:** surahs (Makki/Madani, ayah count), juz, hizb, a page jump, and **search** (FTS5 over the simple text, results open the Uthmani ayah).
- **Verse-list mode:** KFGQPC HAFS font. Tapping an ayah opens a sheet with: tafsir al-Muyassar, play from here, bookmark, copy (text + reference), share, and report an error.
- **Mushaf mode:**
  - A `PageView` of 604 pages that swipes RTL. Each page is drawn line by line from `mushaf_layout.db` with that page's QPC font, which gives the exact Madinah layout.
  - Page fonts download on first use, with a progress indicator. Until then, the verse-list mode stays available.
  - Night mode inverts colors.
- **Other features:**
  - Last-read position, saved automatically.
  - Bookmarks.
  - Switching between the two modes keeps your position.
  - Keep-screen-on while reading.

### 7.4.1 Read-along playback inside the mushaf (ayah-level)
- **Source:** **everyayah.com** per-ayah MP3s (`https://everyayah.com/data/<ReciterFolder>/SSSAAA.mp3`, e.g. `002001.mp3`). Reciters include Minshawi, Husary, Abdul Basit, Alafasy, Sudais, Shuraim, and more. The curated reciter list lives in `assets/data/ayah_reciters.json`.
- **Page toolbar:** ▶️ Play (starts at the **first ayah of the current page**, or at a tapped ayah) · reciter picker (remembered) · ⬇️ Download · 🔁 Repeat.
- **Highlighting:** the ayah being recited is highlighted, and the page **turns automatically** to follow playback.
- **Repeat modes:** ayah × N, page, surah, or a custom range (for memorization).
- **Download:**
  - Choose "this surah" (with a size estimate) or the "whole mushaf" for that reciter.
  - **"Download before playing"** setting: when on, the app never streams. It downloads the files first, then plays.
  - Files are stored per reciter at `audio/ayah/<reciter>/SSSAAA.mp3` and played offline.
- Implemented as a `just_audio` `ConcatenatingAudioSource` of ayah files (gapless), sharing the same `audio_service` handler, so lock-screen controls still work.
- **Tests:** URL builder (`2,1 → 002001.mp3`), page → ayah-range mapping, auto page-turn index.

### 7.5 Quran audio player (full-surah library, mp3quran.net)
- **Reciters:** the reciters screen lists names with a search and riwaya filter (Hafs, Warsh…), favorites, and a cache.
- **Player** (`audio_service` handler, works in the background and from lock-screen and Bluetooth controls):
  - Play/pause, next/previous surah, and seek.
  - Speed: 0.75–1.5×.
  - Repeat: surah or playlist.
  - Sleep timer.
  - A mini player above the bottom navigation bar.
- **Downloads:**
  - Download one surah, or a reciter's whole mushaf.
  - A Wi-Fi-only option, a size estimate, and a free-storage check.
  - Pause/resume, and delete per reciter.
  - Downloaded files play offline automatically.

### 7.6 Extras
- **Qibla:**
  - The compass heading comes from `flutter_compass`, and the Qibla bearing from `adhan`.
  - Shows the Kaaba arrow, the distance to Makkah, and an accuracy indicator.
  - Includes a "figure-8" calibration hint and a phone-flat (tilt) check from `sensors_plus`.
- **Tasbeeh:**
  - Choose the phrase, or add a custom one.
  - Targets of 33, 99, 100, or custom.
  - Counts rounds, with haptic and sound.
  - Keeps a daily history.
- **99 Names:** a list and detail view with meanings.
- **Prayer tracker:** a "صلّيت" (I prayed) check per prayer from Home or the adhan screen, with a weekly view and a streak counter.
- **Reminders:**
  - Morning azkar after Fajr + X min, evening azkar after Asr + X min, and sleep azkar at a set time.
  - "صلّ على النبي ﷺ" every N hours, within the hours you choose.
- **Sources page:** the attributions required by §4.
- **(Later)** a home-screen widget (`home_widget`).

### 7.7 Home and navigation
Bottom tabs: **الرئيسية** (Home) · **القرآن** (Quran) · **الأذكار** (Azkar) · **المزيد** (More: qibla, tasbeeh, names, tracker, settings, sources).

The Home screen shows:
- A hero card with the next prayer and a live countdown.
- Hijri and Gregorian dates.
- Today's 5 prayers with adhan/iqama status and check-in buttons.
- A "continue reading" card.
- A quick grid.
- A Reminder Check warning dot.

---

## 8. Execution Phases

```mermaid
flowchart LR
    P0["0. Setup Flutter, create project"] --> P1["1. Core: theme RTL, router, home skeleton"]
    P1 --> P2["2. Prayer times + Kotlin adhan/iqama + reminder check"]
    P2 --> P3["3. Data pipeline + Azkar"]
    P3 --> P4["4. Quran text, search, tafsir, mushaf"]
    P4 --> P5["5. Reciters player + downloads"]
    P5 --> P6["6. Qibla, tasbeeh, names, tracker, reminders"]
    P6 --> P7["7. Polish, tests, release APK, review PDF"]
```

| Phase | Deliverable you can try |
|---|---|
| 0 | Install the Flutter SDK (`git clone -b stable https://github.com/flutter/flutter ~/development/flutter`), run `flutter doctor`, then `flutter create --org com.faris --project-name noor .` |
| 1 | An Arabic RTL app with tabs, theme, and dark mode |
| 2 | Real prayer times for your location. The adhan plays in full with the screen locked, iqama follows. The checklist screen works. |
| 3 | Verified `azkar.json`, plus the azkar screens with counters |
| 4 | The full Quran (text + mushaf), search, tafsir, bookmarks |
| 5 | Stream/download any reciter, with lock-screen controls |
| 6 | All extras |
| 7 | A signed release APK, the azkar review PDF, and a walkthrough |

I'll show you progress after **each phase**, so you can test on your phone over USB (`flutter run`), and record every completed phase (changes, files, verified commands, and resume steps for future AI models/sessions) in [`PROGRESS.md`](file:///home/faris/Documents/islamic%20app/PROGRESS.md).

### 8.1 Project Skills Workflow (`skill/`)

> [!IMPORTANT]
> **Mandatory before each phase:** Scan the local `skill/` directory (`skill/*/SKILL.md` and `skill/mobile-design/*.md`), read every skill mapped to the current phase, and follow its architecture, coding, UI/UX, RTL, and verification rules. Keep `skill/` out of `pubspec.yaml` assets so it is never bundled into the APK.

| Skill Folder | When to Read & Apply | Key Focus |
|---|---|---|
| `skill/flutter-expert/` | **Phases 0–7** (all Flutter work) | Flutter 3 / Dart 3 widget architecture, Riverpod patterns, performance, multi-platform readiness |
| `skill/dart/` | **Phases 0–7** (all Dart code) | Idiomatic Dart 3 conventions, null-safety, error handling, clean code structure |
| `skill/mobile-developer/` | **Phases 0–6** (architecture & data) | Offline-first architecture, local storage, background tasks, battery & network hygiene |
| `skill/mobile-design/` | **Phases 1, 3, 4, 5, 6, 7** (all screens) | Touch targets, typography (`mobile-typography.md`), color system (`mobile-color-system.md`), navigation (`mobile-navigation.md`), Android/iOS platform guides |
| `skill/ui-ux-pro-max/` | **Phases 1, 3, 4, 5, 6, 7** (UI/UX polish) | Comprehensive mobile UI/UX design system, color palettes, typography hierarchy, component layout & visual polish |
| `skill/material-design/` | **Phases 1–7** (Flutter Material 3) | Material Design 3 elevation, motion, surfaces, dark mode, and consistent Android/Flutter components |
| `skill/i18n-localization/` | **Phases 1–6** (all UI strings & layouts) | Arabic RTL layout mirroring, zero hardcoded UI strings, directional icons & spacing |
| `skill/android-dev/` | **Phases 0, 2, 5, 7** (Android native & build) | Android permissions, foreground services, `AlarmManager`, Play policy compliance, release builds |
| `skill/kotlin/` | **Phase 2** (`android/.../adhan/*.kt`) | Clean Kotlin patterns for `AdhanBridge`, `AdhanPlaybackService`, `AdhanActivity`, `BootAndTimeReceiver` |
| `skill/android_ui_verification/` | **Phases 2, 4, 5, 7** (device testing) | Automated UI checks and ADB verification flows on the connected Android device |
| `skill/mobile-security-coder/` | **Phases 2, 4, 5, 7** (mobile security) | Secure mobile coding, safe `AndroidManifest.xml` exported components, HTTPS-only downloads, storage hygiene |
| `skill/security-and-hardening/` | **Phases 3, 5, 7** (hardening & release) | Input/URL validation, SQLite/JSON safety, supply-chain & release APK hardening checks |

---

## 9. Verification Plan

### Automated tests (`flutter test`)
- **Prayer times:**
  - Cairo (30.0444, 31.2357) and Makkah on fixed dates, compared with published Egyptian-method times. Tolerance ±1 min.
  - **DST:** using `timezone` (Africa/Cairo), compute the day before and after the DST start (last Friday of April) and end (last Thursday of October). There must be no 1-hour gaps or duplicates, and the UTC instants must change smoothly.
  - High-latitude rule applied (e.g. Oslo in June) without crashes.
- **Scheduler:** 7 days × (5 adhan + 5 iqama) = 70 events, all in the future, ordered, with unique IDs. Iqama = adhan + offset. Disabled prayers are excluded.
- **Qibla:** Cairo ≈ 136°, London ≈ 119° (±1°).
- **Content integrity:** all the checks in §5 (114 / 6236, per-surah counts, cross-source equality, tafsir completeness, azkar references, SHA-256 manifest).
- **Logic:** zikr counter, tasbeeh rounds, last-read persistence, audio URL builder (`server + 001.mp3`).
- **Static analysis:** `flutter analyze` with zero errors.
- **Builds:** `flutter build apk --release` succeeds.

### Manual verification (on your phone)
1. Set a prayer adjustment so the adhan falls 2 minutes from now, with iqama at +1 min. Lock the screen. The **full adhan** should play and the adhan page should appear over the lock screen, then the iqama.
2. Reboot the phone. Alarms should still fire (check via the Reminder Check screen and a test alarm).
3. Change the phone's time zone or time manually. The displayed times and alarms should update.
4. Play a surah, leave the app, and control it from the lock screen. Download a surah, turn on airplane mode, and play it.
5. Open the mushaf (download page fonts once), then go offline and browse pages.
6. Compare the Qibla with Google Qibla Finder.
7. **A sheikh/hafiz reviews the azkar PDF and spot-checks the mushaf.**

---

## 10. iOS Notes (later)

- The code stays iOS-compatible, except the Kotlin alarm module, which gets an iOS equivalent.
- **iOS limits notification sounds to 30 s.** So the adhan notification plays the first 30 s, and tapping it opens the app to finish the adhan. All iOS prayer apps work this way.
- **Testing without a paid account:**
  - A free Apple ID + Xcode needs a **Mac**, and the install expires after 7 days.
  - Codemagic CI can build without a Mac, but installing on a real device still needs signing.
  - The \$99/yr Apple Developer account is only needed when you publish.

---

## 11. Open Items

> [!IMPORTANT]
> 1. **Adhan/iqama recordings:** do you have favorite muezzins? I'll find options with clear licenses in Phase 2.
> 2. **App name and colors:** "نور" with green and gold is a placeholder.
> 3. Anything to **add or remove** from §2 Decisions?
>
> Approve this plan (or the parts you want changed) and I'll start with Phase 0.
