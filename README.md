# نور — Noor Islamic App

**نور (Noor)** is an ad-free, offline-first, Arabic-only (RTL) Islamic companion app built with **Flutter** and **native Android Kotlin**. Zero ads, zero analytics, zero tracking, and zero accounts — every religious text is sourced verbatim from verified Islamic authorities and SHA-256 locked in [`assets/data/MANIFEST.json`](assets/data/MANIFEST.json).

[![Download Latest APK](https://img.shields.io/badge/Download-APK%20v1.0.0-134E36?style=for-the-badge&logo=android)](https://github.com/farisemad3030-sudo/noor-islamic-app/releases/latest)

---

## Features

- **Offline Prayer Times & Adhan / Iqama (`adhan_dart` + Native Kotlin):**
  - Accurate offline prayer calculations with Hijri date adjustment, manual DST override, high-latitude rules, and per-prayer minute offsets.
  - Reliable Android `AlarmManager` exact scheduling (`AdhanPlaybackService`, `AdhanActivity`, `BootAndTimeReceiver`) with two customizable alert styles: **Full-Screen Lock-Screen Adhan** or **Floating Heads-Up Banner**.
  - Persistent silent **Next-Prayer Countdown Bar** in the notification shade (auto-restores on Clear All) plus built-in **OEM Auto-Start & Battery Diagnostic** screen (Xiaomi MIUI/HyperOS, Samsung, Huawei, OPPO/Realme/OnePlus, Vivo).
- **Quran & 604-Page Madinah Mushaf (`assets/data/quran.db` + `mushaf_layout.db`):**
  - 114 suras, 6,236 ayahs, and full **Tafsir al-Muyassar** — verified against KFGQPC 1441H with zero harakat mismatches.
  - Authentic 15-line Madinah Mushaf layout (83,665 QPC V2 tokens), independent Day/Night reading mode, zoomable reflow (`A+` / `A-`) preserving diacritics, offline **FTS5 instant search**, bookmarks, and Khatmah progress.
- **Dual Quran Audio Engine (`just_audio` + `audio_service`):**
  - **19 EveryAyah** ayah-by-ayah reciters with live read-along highlighting and auto page-turn, plus **244 MP3Quran** full-surah reciters with simultaneous stream + offline caching.
  - Lock-screen & notification shade media controls and instant reciter switching.
- **Verified Hisn al-Muslim Azkar (`assets/data/azkar.json`):**
  - 133 categories / 302 verified Azkar with interactive tap counters, haptic feedback, and scheduled Morning / Evening / Sleep & Salawat reminders.
- **Native Android Home Screen Widgets:**
  - **Next Prayer & 5-Prayer Strip Widget** and interactive **Daily Zikr Widget** (with `قرأت ✓` counter, `التالي ↻` next zikr, dark/light themes, deep-linking straight to the active Azkar category, and 1-tap pinning).
- **Islamic Extras:**
  - Smooth tilt-compensated **Qibla Compass**, custom **Tasbeeh Counter**, **99 Names of Allah** (with meanings), **Prayer Tracker**, and a full **Sources & Licenses** audit screen.

---

## Screenshots

| Home (Dark) | Home (Light) | Madinah Mushaf | Reciters Library |
| :---: | :---: | :---: | :---: |
| ![Home Dark](screenshots/01_home_dark.png) | ![Home Light](screenshots/22_home_light.png) | ![Mushaf Page 1](screenshots/06_mushaf_page1.png) | ![Reciters](screenshots/11_reciters_library.png) |

| Azkar Reader | Qibla Compass | 99 Names of Allah | Home Widgets |
| :---: | :---: | :---: | :---: |
| ![Azkar](screenshots/13_azkar_reader_morning.png) | ![Qibla](screenshots/15_qibla_compass.png) | ![Names of Allah](screenshots/17_names_of_allah.png) | ![Widgets](screenshots/20_widgets_settings.png) |

See [`screenshots/`](screenshots/) for all 23 real-device captures.

---

## Religious Text Verification

All religious texts are programmatically downloaded, verified, and locked via [`tool/build_data.dart`](tool/build_data.dart) and [`tool/sources.yaml`](tool/sources.yaml):

- **Quran & Mushaf:** King Fahd Glorious Quran Printing Complex (KFGQPC) / Tanzil & QPC V2 15-line layout.
- **Tafsir:** Tafsir al-Muyassar (KFGQPC).
- **Azkar:** *Hisn al-Muslim* by Sheikh Sa'id bin Ali bin Wahf al-Qahtani.
- **99 Names of Allah:** *Sharh Asma' Allah al-Husna* by Sheikh Sa'id bin Ali bin Wahf al-Qahtani.
- **Printable Scholar Review Packet:** [`docs/noor_religious_text_review.pdf`](docs/noor_religious_text_review.pdf).

---

## Build & Test

Requires **Flutter 3.50+** / **Dart 3.14+** and Android SDK 34+.

```bash
# Install dependencies
flutter pub get

# Verify all SHA-256 locked religious data assets offline
dart run tool/build_data.dart --offline

# Run static analysis & unit/widget tests (47 tests)
flutter analyze
flutter test

# Build release APK
flutter build apk --release
```

---

## Privacy

Noor contains **no ads, no analytics SDKs, no crash telemetry, and no user accounts**. All prayer times, Quran text, Tafsir, Azkar, and 99 Names work 100% offline. Network access is used solely when you stream/download optional Quran audio recitations or Mushaf page fonts.
