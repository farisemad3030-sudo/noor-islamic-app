<div align="center">

<img src="docs/assets/banner-hero.png" alt="Noor — Offline-First Arabic Islamic App" width="100%" />

<br />
<br />

# نور — Noor Islamic App

**Ad-free, offline-first, Arabic-only (RTL) Islamic companion for Android — built with Flutter & native Kotlin.**

<p>
  <a href="https://github.com/farisemad3030-sudo/noor-islamic-app/releases/latest">
    <img src="https://img.shields.io/github/v/release/farisemad3030-sudo/noor-islamic-app?style=for-the-badge&logo=android&logoColor=white&color=134E36&label=Download%20APK" alt="Download Latest APK" />
  </a>
  <a href="https://github.com/farisemad3030-sudo/noor-islamic-app/releases">
    <img src="https://img.shields.io/github/downloads/farisemad3030-sudo/noor-islamic-app/total?style=for-the-badge&color=C9A34E&labelColor=0B2B1E&label=Downloads" alt="Downloads" />
  </a>
  <img src="https://img.shields.io/badge/Platform-Android%207.0%2B-0E4A33?style=for-the-badge&logo=android&logoColor=E0C67A" alt="Android 7.0+" />
  <img src="https://img.shields.io/badge/Stack-Flutter%20%2B%20Kotlin-0B2B1E?style=for-the-badge&logo=flutter&logoColor=E0C67A" alt="Flutter + Kotlin" />
</p>

<p>
  <img src="https://img.shields.io/badge/Ads%20%26%20Trackers-Zero-146C43?style=flat-square" alt="Zero Ads" />
  <img src="https://img.shields.io/badge/Offline--First-100%25-146C43?style=flat-square" alt="100% Offline" />
  <img src="https://img.shields.io/badge/Religious%20Text-SHA--256%20Locked-B8923A?style=flat-square" alt="SHA-256 Locked" />
  <img src="https://img.shields.io/badge/Tests-47%2F47%20Passing-146C43?style=flat-square" alt="47/47 Tests Passing" />
  <img src="https://img.shields.io/badge/Release%20RAM-~127%20MB%20PSS-0E4A33?style=flat-square" alt="~127 MB RAM" />
</p>

<p>
  <a href="#interface-tour">Interface Tour</a> •
  <a href="#why-noor">Why Noor?</a> •
  <a href="#features">Features</a> •
  <a href="#architecture">Architecture</a> •
  <a href="#religious-text-integrity">Religious Integrity</a> •
  <a href="#install--build">Install & Build</a>
</p>

</div>

---

## Interface Tour

<div align="center">
  <img src="docs/assets/showcase-strip.png" alt="Noor Real-Device Interface Tour" width="100%" />
</div>

<br />

### Dual-Theme Craftsmanship — Emerald Night & Warm Parchment

<div align="center">
  <img src="docs/assets/theme-comparison.png" alt="Noor Dark vs Light Theme Comparison" width="100%" />
</div>

<br />

<details>
<summary><strong>Explore all 23 real-device screenshots (click to expand)</strong></summary>
<br />

#### Prayer Times, Adhan & Diagnostics
| Home (Dark) | Prayer Times | Adhan & Iqama Settings | Reminder & Auto-Start Check |
| :---: | :---: | :---: | :---: |
| ![Home Dark](screenshots/01_home_dark.png) | ![Prayer Times](screenshots/02_prayer_times.png) | ![Prayer Settings](screenshots/03_prayer_settings.png) | ![Reminder Check](screenshots/04_reminder_check.png) |

#### Quran, 604-Page Madinah Mushaf & Audio
| Surah Index | Mushaf Page 1 | Mushaf Page 604 | Verse List & Tafsir |
| :---: | :---: | :---: | :---: |
| ![Quran Index](screenshots/05_quran_index.png) | ![Mushaf Page 1](screenshots/06_mushaf_page1.png) | ![Mushaf Page 604](screenshots/07_mushaf_page604.png) | ![Verse List](screenshots/08_verse_list.png) |

| Instant FTS5 Search | Bookmarks & Khatmah | 263 Reciters Library | Notification Shade |
| :---: | :---: | :---: | :---: |
| ![Search](screenshots/09_quran_search.png) | ![Bookmarks](screenshots/10_quran_bookmarks.png) | ![Reciters](screenshots/11_reciters_library.png) | ![Notifications](screenshots/23_notification_shade.png) |

#### Azkar, Widgets & Islamic Extras
| Azkar Categories | Morning Azkar Reader | Qibla Compass | Tasbeeh Counter |
| :---: | :---: | :---: | :---: |
| ![Azkar Categories](screenshots/12_azkar_categories.png) | ![Morning Azkar](screenshots/13_azkar_reader_morning.png) | ![Qibla](screenshots/15_qibla_compass.png) | ![Tasbeeh](screenshots/16_tasbeeh_counter.png) |

| 99 Names of Allah | Prayer Tracker | Azkar Reminders | Home Widgets & More |
| :---: | :---: | :---: | :---: |
| ![Names of Allah](screenshots/17_names_of_allah.png) | ![Prayer Tracker](screenshots/18_prayer_tracker.png) | ![Reminders](screenshots/19_reminders_settings.png) | ![Widgets](screenshots/20_widgets_settings.png) |

| More Screen | Sources & Licenses | Home (Light) |
| :---: | :---: | :---: |
| ![More](screenshots/14_more_screen.png) | ![Sources](screenshots/21_sources_licenses.png) | ![Home Light](screenshots/22_home_light.png) |

</details>

---

## Why Noor?

| Dimension | Noor (`نور`) | Typical Islamic Apps |
| :--- | :--- | :--- |
| **Ads & Tracking** | **0 ads, 0 analytics SDKs, 0 accounts** | Pop-up interstitials, ad SDKs, location brokers |
| **Offline Capability** | **100% offline** (prayers, Quran, Tafsir, Azkar, 99 Names) | Partial or network-gated features |
| **Religious Text Safety** | **SHA-256 locked** verbatim KFGQPC & Hisn al-Muslim data | Unaudited copies or AI-paraphrased text |
| **Adhan Reliability** | Native Kotlin `AlarmManager` + boot recovery + OEM Auto-Start guide | Killed in background on Xiaomi / Huawei / Samsung |
| **Real-Device Footprint** | **126.9 MB** PSS RAM • **8 ms** median frame time | Heavy WebViews & background ad services |

---

## Features

<table>
<tr>
<td width="50%" valign="top">

### Prayer Times & Native Adhan
- Offline astronomical calculation (`adhan_dart`) with Hijri offset, manual DST override, high-latitude rules, and per-prayer minute calibration.
- **Two Adhan Alert Styles:** Full-Screen Lock-Screen Adhan (`AdhanActivity`) or Branded Floating Heads-Up Banner (`RemoteViews`) with `صلّيت ✓` and `إيقاف الأذان`.
- Persistent silent **Next-Prayer Countdown Bar** with live 5-prayer strip that auto-restores after Clear All.
- Built-in **OEM Auto-Start & Battery Diagnostic** launcher for Xiaomi MIUI/HyperOS, Samsung, Huawei, OPPO/Realme/OnePlus, and Vivo.

</td>
<td width="50%" valign="top">

### 604-Page Madinah Mushaf & Tafsir
- **114 Suras / 6,236 Ayahs** + complete **Tafsir al-Muyassar**, verified against KFGQPC 1441H with **0 harakat mismatches**.
- Authentic **15-line Madinah Mushaf** (`83,665` QPC V2 tokens), on-demand page fonts, independent Day/Night reading toggle, and diacritics-safe zoom (`A+` / `A-`).
- Fast SQLite page-window cache (`12-page` LRU) for smooth page flipping.
- Instant offline **FTS5 search**, ayah bookmarks, and Khatmah progress tracking.

</td>
</tr>
<tr>
<td width="50%" valign="top">

### Dual Quran Audio Engine
- **19 EveryAyah Reciters** for ayah-by-ayah playback with live read-along highlighting, instant live reciter switching, and automatic page-turning.
- **244 MP3Quran Reciters** for full-surah streaming with simultaneous offline caching.
- Full Android **`audio_service`** lock-screen & notification-shade media controls (`R8` resource-safe via `keep.xml`).

</td>
<td width="50%" valign="top">

### Azkar, Home Widgets & Extras
- **Hisn al-Muslim:** 133 categories / 302 verified Azkar with interactive tap counters, haptics, and Morning / Evening / Sleep & Salawat scheduled reminders.
- **Native Android Home Widgets:** Next-Prayer Countdown & 5-Prayer Strip + interactive **Daily Zikr Widget** (`قرأت ✓` counter, `التالي ↻` next zikr, dark/light themes, deep-link to active Azkar category, 1-tap pinning).
- Smooth tilt-compensated **Qibla Compass**, custom **Tasbeeh Counter**, **99 Names of Allah**, **Prayer Tracker**, and **Sources & Licenses** audit page.

</td>
</tr>
</table>

---

## Architecture

```mermaid
flowchart TB
    subgraph UI["Flutter Presentation Layer (RTL • Riverpod 3 • GoRouter)"]
        Home["Home & Prayer Dashboard"]
        Mushaf["604-Page Madinah Mushaf & Tafsir"]
        Azkar["Hisn al-Muslim Azkar"]
        Extras["Qibla • Tasbeeh • 99 Names • Tracker • Widgets"]
    end

    subgraph Audio["Dual Quran Audio Engine"]
        EA["EveryAyah Ayah-by-Ayah (19 Reciters)"]
        MP3["MP3Quran Full Surah (244 Reciters)"]
        Media["just_audio + audio_service MediaSession"]
        EA --> Media
        MP3 --> Media
    end

    subgraph Data["Offline Verified Data Layer (SHA-256 Locked)"]
        QDB[("quran.db\n114 Suras • 6,236 Ayahs • Tafsir • FTS5")]
        MDB[("mushaf_layout.db\n604 Pages • 83,665 QPC V2 Tokens")]
        JSON[("azkar.json (302) &\nnames_of_allah.json (99)")]
        Manifest["MANIFEST.json\n13 Assets Verified"]
    end

    subgraph Native["Native Android Kotlin Layer"]
        Adhan["AdhanBridge • AdhanPlaybackService\nAdhanActivity • BootAndTimeReceiver"]
        Notif["Persistent Prayer Bar &\nHeads-Up Banner + CountdownRestorer"]
        Rem["ReminderBridge &\nReminderAlarmReceiver"]
        Wid["WidgetBridge • NextPrayerWidget\nDailyZikrWidget • WidgetStore"]
    end

    Home --> Adhan
    Home --> Notif
    Mushaf --> QDB
    Mushaf --> MDB
    Mushaf --> Audio
    Azkar --> JSON
    Azkar --> Rem
    Extras --> JSON
    Extras --> Wid
    QDB -.-> Manifest
    MDB -.-> Manifest
    JSON -.-> Manifest

    style UI fill:#0B2B1E,stroke:#E0C67A,color:#F5F1E4
    style Audio fill:#0E3A29,stroke:#C9A34E,color:#F5F1E4
    style Data fill:#124632,stroke:#E0C67A,color:#F5F1E4
    style Native fill:#082218,stroke:#C9A34E,color:#F5F1E4
```

---

## Religious Text Integrity

Zero AI-authored religious text is permitted anywhere in Noor. All 13 bundled data assets are built programmatically via [`tool/build_data.dart`](tool/build_data.dart), pinned in [`tool/sources.yaml`](tool/sources.yaml), and cryptographically locked in [`assets/data/MANIFEST.json`](assets/data/MANIFEST.json):

| Dataset | Verified Source | Scope |
| :--- | :--- | :--- |
| **Quran Text & Mushaf Layout** | King Fahd Glorious Quran Printing Complex (KFGQPC 1441H) / Tanzil & QPC V2 | 114 suras • 6,236 ayahs • 604 pages • 0 harakat mismatches |
| **Tafsir** | Tafsir al-Muyassar (KFGQPC) | All 6,236 ayahs indexed offline |
| **Azkar** | *Hisn al-Muslim* — Sheikh Sa'id bin Ali bin Wahf al-Qahtani | 133 chapters • 302 verified Azkar |
| **99 Names of Allah** | *Sharh Asma' Allah al-Husna* — Sheikh Sa'id bin Ali bin Wahf al-Qahtani | 99 names with classical Arabic explanations |
| **Scholar Review Packet** | Printable Arabic Audit Document | [`docs/noor_religious_text_review.pdf`](docs/noor_religious_text_review.pdf) |

---

## Install & Build

### Download Ready-to-Install Android APK
Grab the latest verified release directly from [**GitHub Releases (`v1.0.0`)**](https://github.com/farisemad3030-sudo/noor-islamic-app/releases/latest) (`noor-v1.0.0.apk`, Android 7.0+).

### Build From Source
Requires **Flutter 3.50+**, **Dart 3.14+**, and **Android SDK 34+**.

```bash
# 1. Clone the repository
git clone https://github.com/farisemad3030-sudo/noor-islamic-app.git
cd noor-islamic-app

# 2. Install Flutter packages
flutter pub get

# 3. Verify all 13 SHA-256 locked religious data assets offline
dart run tool/build_data.dart --offline

# 4. Run static analysis & automated tests (47 tests)
flutter analyze
flutter test

# 5. Build the release APK
flutter build apk --release
```

---

## Privacy Promise

Noor contains **no advertisements, no third-party analytics, no crash telemetry, and no user accounts**. Prayer times, Adhan alerts, Quran text, Tafsir, Azkar, Qibla, Tasbeeh, and the 99 Names of Allah operate **100% offline**. Network access is used exclusively when you choose to stream/download Quran recitations or Mushaf page fonts.

---

<div align="center">
  <sub>Built with care by <a href="https://github.com/farisemad3030-sudo">Faris Emad Al-Yamani</a> • See <a href="PROGRESS.md">PROGRESS.md</a> for full engineering & QA logs.</sub>
</div>
