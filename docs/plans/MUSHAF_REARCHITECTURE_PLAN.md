# Production Architecture Re-Implementation Plan: Noor Madinah Mushaf
## Based on King Fahd Complex (KFGQPC 1441H) Standard & Production Architecture Guide

> **Reference Specification:** 604 Pages · 15 Lines per Page · 60/120 FPS Offline-First Architecture based on [`quran_app_architecture_guide.md`](file:///home/faris/Desktop/quran_app_architecture_guide.md).

---

## 1. Executive Summary & Architectural Goals

The current Mushaf implementation in Noor (`lib/features/quran/mushaf_page_reader.dart`) successfully bundles all 604 pages offline (42 MB) and resolves Android 15 GPU texture inversion issues. However, it is currently consolidated inside a large single monolithic file (~1,160 lines) with tight coupling between gestures, canvas painting, audio listeners, and UI chrome.

This re-architecture decomposes the Mushaf module into **independent, single-responsibility layers** mirroring the production patterns used by top-tier Quran applications (such as *Ayah* and *Quran.com*):

```mermaid
flowchart TD
    subgraph UI_Layer["1. Presentation & Compositing (60/120 FPS)"]
        Pager["MushafPagerContainer (Directionality RTL, PageView 604)"]
        Arbiter["MushafGestureArbiter (Pinch-Lock, Double-Tap 2.2x, Slop Snap)"]
        Canvas4["4-Layer Compositor (Paper -> Highlight -> Chrome -> Ink)"]
        BottomSheet["ContextualAyahSheet (3-Snap: Action 18% / Split 55% / Full 92%)"]
    end

    subgraph Domain_Layer["2. Reactive Coordinators & Geometry"]
        HitTester["MushafHitTester (Two-Pass Normalized [0..1] with Touch Slop)"]
        HighlightPainter["MushafHighlightPainter (Seamless Path Union, 0ms Seam)"]
        PlaybackCoordinator["MushafPlaybackCoordinator (Follow-Reciter State Machine)"]
    end

    subgraph Data_Layer["3. Offline Storage & Caching"]
        LRU["PageLayoutMemoryCache (15 Lines + Bounds, [P-5..P+5])"]
        LayoutDB[("mushaf_layout.db (15-line tokens & normalized bounds)")]
        QuranDB[("quran.db (Text, FTS5, Muyassar Tafsir)")]
        AssetPNGs["assets/mushaf/p001.png..p604.png (Prewarmed Texture Cache)"]
    end

    Pager --> Arbiter
    Arbiter --> Canvas4
    Arbiter --> HitTester
    HitTester --> LRU
    LRU --> LayoutDB
    Canvas4 --> HighlightPainter
    PlaybackCoordinator --> HighlightPainter
    PlaybackCoordinator --> Pager
    BottomSheet --> QuranDB
```

---

## 2. Six Core Architectural Pillars

### Pillar 1: 4-Layer Compositing Stack (Layer 0–3)
To ensure diacritics (Tashkeel), verse pause marks (Waqf), and Uthmanic calligraphy strokes remain **100% crisp and un-muddied**, we strictly separate the visual stack into four independent layers:

```text
┌───────────────────────────────────────────────────────────────┐
│ Layer 3: Calligraphy Ink Layer (KFGQPC 1441H Artwork)         │  <- Tinted with BlendMode.srcIn / Calibrated Matrix
├───────────────────────────────────────────────────────────────┤
│ Layer 2: Decorative Chrome (Borders, Cartouche, Ornaments)    │  <- SurahNames.ttf + Header Banners
├───────────────────────────────────────────────────────────────┤
│ Layer 1: Dynamic Overlays (Audio Highlight, User Selection)   │  <- CustomPainter (BEHIND INK, Repaints ONLY this layer)
├───────────────────────────────────────────────────────────────┤
│ Layer 0: Paper Canvas (Day / Sepia / Night / AMOLED)         │  <- Theme Background (#FFFDF7 / #0A1712)
└───────────────────────────────────────────────────────────────┘
```

* **Zero-Jank Dark Mode:** The calligraphy ink layer is rendered over Layer 1 without negative `ColorMatrix` inversion that erodes Arabic strokes or inverts ornaments.
* **Repaint Isolation:** Layer 1 is wrapped in an independent `RepaintBoundary` driven by `ValueListenable<HighlightOverlayState>`, so 30–50ms audio position ticks **never repaint the ink or chrome layers**.

---

### Pillar 2: Seamless Multi-Line Ayah Highlight (`Path.combine`)
* **Problem:** In standard painting, multi-line verses draw multiple overlapping rectangles, causing visible "staircase" double-opacity seams at line transitions.
* **Solution:** Group all line segments for the active verse, inflate each slightly (`padX = width * 0.004`, `padY = height * 0.0015`), add subtle corner radii (`6px`), and combine them via:
  ```dart
  unifiedPath = Path.combine(PathOperation.union, unifiedPath, segmentRRectPath);
  ```
  This guarantees a **single unified vector path** with uniform translucent gold/teal opacity and zero seams.

---

### Pillar 3: Two-Pass Normalized Touch Hit-Testing (`MushafHitTester`)
* **Coordinate Space:** Normalized `[0.0, 1.0]` coordinates relative to the canonical Mushaf content box (aspect ratio `756 / 1241` for pages 3–604, `583 / 800` for pages 1–2).
* **Two-Pass Algorithm:**
  1. **Pass 1 (Exact Inclusion):** In-memory check against the active page's line segments (`< 0.01 ms`).
  2. **Pass 2 (Touch-Slop Tolerance):** If the tap falls in the inter-line margin or beside a verse marker, find the nearest verse segment within a Euclidean distance threshold of `0.025` (~10–12dp).
  3. **Fallback:** If outside tolerance, seamlessly toggle the reader chrome (AppBar & BottomBar).

---

### Pillar 4: Conflict-Free Gesture Arbiter (Pinch-to-Zoom vs. Swipe)
* **Problem:** Standard `InteractiveViewer` nested in `PageView` causes gesture fighting: single-finger horizontal panning accidentally flips pages, and pinch gestures trigger unexpected page shifts.
* **Arbiter State Machine:**
  1. **Multi-Pointer Lock:** The instant `pointerCount >= 2` (pinch starts), lock `PageView` scrolling (`NeverScrollableScrollPhysics`).
  2. **Scale Lock:** If `scale > 1.02`, keep `PageView` locked so 100% of single-finger drags pan the zoomed page.
  3. **Micro-Zoom Snap:** When pinch ends and `scale <= 1.02`, smoothly snap back to `1.0x` and unlock `PageView`.
  4. **Focal Double-Tap:** Double-tapping toggles smoothly between `1.0x` and `2.2x` anchored at the exact tap focal point using `Matrix4Tween`.

---

### Pillar 5: Audio Follow-Reciter State Machine (`PlaybackCoordinator`)
* **Problem:** Blindly calling `animateToPage` when audio crosses page boundaries abruptly interrupts users who manually swipe ahead to inspect neighboring pages.
* **Solution:**
  - Maintain an `isFollowingReciter` boolean flag (defaults to `true` when playing).
  - If a user-initiated swipe occurs (`UserScrollNotification`), set `isFollowingReciter = false` and show an unobtrusive floating pill: *"العودة إلى القارئ (Page X • Ayah Y)"*.
  - When `isFollowingReciter == true` and `activeAyah.page != currentPage`, smoothly animate (`350ms Curves.easeOutCubic`) to the new page.
  - Tapping the floating pill re-enables `isFollowingReciter = true` and jumps to the active verse.

---

### Pillar 6: Production 3-Snap Contextual Tafsir Sheet
* **Snap 1 (Compact Action Bar, ~18% height):** Shows Surah, Ayah, Page, and immediate action buttons (**تلاوة من هنا**, **علامة مرجعية**, **نسخ**, **مشاركة**, **عرض التفسير**), leaving the Mushaf page visible above.
* **Snap 2 (Split Tafsir View, ~55% height):** Displays the Uthmanic verse text (rendered in `Amiri` with proper `StrutStyle` and `TextHeightBehavior` to avoid diacritic clipping) and Al-Tafsir Al-Muyassar.
* **Snap 3 (Full-Screen Reading, ~92% height):** For extended study, with next/previous verse navigation buttons.

---

## 3. Modular File Structure

We will reorganize the Mushaf code under a dedicated `lib/features/quran/mushaf/` directory:

```text
lib/features/quran/mushaf/
├── mushaf_theme.dart                 # Theme tokens: Day, Sepia, Night Emerald, AMOLED
├── mushaf_hit_tester.dart            # Two-pass normalized [0..1] coordinate hit-testing
├── mushaf_highlight_painter.dart     # Layer 1: Seamless Path.combine(union) highlights
├── mushaf_page_canvas.dart           # 4-Layer composited canvas (Paper, Overlay, Ink)
├── mushaf_gesture_arbiter.dart       # Conflict-free Pinch/Pan & Double-tap zoom controller
├── mushaf_playback_coordinator.dart  # Audio follow-reciter state machine & auto page-turn
├── mushaf_page_reader.dart           # Main page reader orchestrating the components
└── mushaf_bottom_sheet.dart          # 3-snap contextual action & Tafsir sheet
```

---

## 4. Phased Implementation Roadmap

```mermaid
flowchart LR
    Phase1["Phase 1: Core Engine & Geometry"] --> Phase2["Phase 2: 4-Layer Canvas & Highlights"]
    Phase2 --> Phase3["Phase 3: Gesture Arbiter & Zoom"]
    Phase3 --> Phase4["Phase 4: Audio Follow Coordinator"]
    Phase4 --> Phase5["Phase 5: 3-Snap Tafsir & QA"]
```

### Phase 1: Core Engine, Theming & Geometry
- Create `mushaf_theme.dart` with semantic palettes: Day (`#FBF8F0`), Sepia (`#F4EAD5`), Night Emerald (`#0A1712`), and AMOLED Black (`#000000`).
- Implement `mushaf_hit_tester.dart` with exact mathematical coordinate transformation, aspect ratio letterboxing, and two-pass tolerance slop (`0.025`).
- Add unit tests validating hit-testing accuracy across all 15 lines of standard and medallion pages.

### Phase 2: 4-Layer Compositing Canvas & Seamless Highlight
- Implement `mushaf_highlight_painter.dart` utilizing `Path.combine(PathOperation.union)`.
- Build `mushaf_page_canvas.dart` implementing Layer 0 (Paper), Layer 1 (Highlight Underlay), and Layer 3 (Ink Artwork).
- Connect `RepaintBoundary` and `ValueListenable<HighlightOverlayState>` so audio highlight updates consume 0ms I/O on UI thread.

### Phase 3: Conflict-Free Gesture Arbiter
- Build `mushaf_gesture_arbiter.dart` managing multi-pointer tracking (`Listener` running before GestureArena).
- Integrate single-finger pan lock when `scale > 1.02` and PageView scroll release when `scale == 1.0x`.
- Implement focal double-tap animation (`Matrix4Tween` to 2.2x).

### Phase 4: Audio-Page Sync Coordinator
- Build `mushaf_playback_coordinator.dart` tracking `isFollowingReciter`.
- Integrate non-blocking floating pill when user scrolls away during audio playback.
- Coordinate smooth 350ms page turns on page boundary crossing.

### Phase 5: 3-Snap Contextual Tafsir Sheet & Integration Verification
- Refactor `tafsir_sheet.dart` into `mushaf_bottom_sheet.dart` supporting 3 snap sizes (18%, 55%, 92%).
- Verify typography with `Amiri`, ensuring narrow no-break space (`\u202F`) for waqf marks and zero diacritic truncation.
- Run complete test suite (`flutter test`, `flutter analyze`) and build release APK.
