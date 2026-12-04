import 'dart:collection';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../quran_models.dart';

/// Immutable composite identifier for a Quranic verse `(surah, ayah)`.
@immutable
class AyahKey {
  const AyahKey(this.surah, this.ayah);

  final int surah; // 1..114
  final int ayah; // 1..286

  String get verseKey => '$surah:$ayah';
  (int, int) get tuple => (surah, ayah);

  @override
  bool operator ==(Object other) =>
      other is AyahKey && other.surah == surah && other.ayah == ayah;

  @override
  int get hashCode => (surah << 9) | ayah;

  @override
  String toString() => 'AyahKey($surah:$ayah)';
}

/// Normalized `[0.0 .. 1.0]` horizontal line-run bounding rectangle for a single
/// `(surah, ayah)` segment on a 15-line KFGQPC 1441H Mushaf page.
@immutable
class AyahLineRect {
  const AyahLineRect({
    required this.surah,
    required this.ayah,
    required this.lineNumber,
    required this.minX,
    required this.minY,
    required this.maxX,
    required this.maxY,
  });

  final int surah;
  final int ayah;
  final int lineNumber; // 1..15
  final double minX;
  final double minY;
  final double maxX;
  final double maxY;

  AyahKey get key => AyahKey(surah, ayah);

  bool contains(double nx, double ny) =>
      nx >= minX && nx <= maxX && ny >= minY && ny <= maxY;

  /// Shortest Euclidean distance from normalized point `(nx, ny)` to this
  /// rectangle (`0.0` when `(nx, ny)` lies inside or on the boundary).
  double distanceTo(double nx, double ny) {
    final dx = math.max(0.0, math.max(minX - nx, nx - maxX));
    final dy = math.max(0.0, math.max(minY - ny, ny - maxY));
    return math.sqrt(dx * dx + dy * dy);
  }

  Rect toNormalizedRect() => Rect.fromLTRB(minX, minY, maxX, maxY);

  Rect toCanvasRect(Rect contentRect) => Rect.fromLTRB(
        contentRect.left + minX * contentRect.width,
        contentRect.top + minY * contentRect.height,
        contentRect.left + maxX * contentRect.width,
        contentRect.top + maxY * contentRect.height,
      );
}

/// Pre-computed in-memory geometry & metadata for a single Mushaf page (`1..604`).
/// Enables `< 0.01 ms` synchronous tap hit-testing and `O(1)` highlight segment lookup
/// with zero allocations or I/O on the UI/raster threads.
@immutable
class MushafPageLayout {
  const MushafPageLayout({
    required this.pageNumber,
    required this.aspectRatio,
    required this.segments,
    required this.segmentsByAyah,
    required this.ayahsByKey,
  });

  factory MushafPageLayout.fromPageData(MushafPageData pageData) {
    final segments = MushafHitTester.buildPageSegments(pageData);
    final grouped = <AyahKey, List<AyahLineRect>>{};
    for (final seg in segments) {
      grouped.putIfAbsent(seg.key, () => <AyahLineRect>[]).add(seg);
    }
    final immutableGrouped = <AyahKey, List<AyahLineRect>>{
      for (final entry in grouped.entries)
        entry.key: List<AyahLineRect>.unmodifiable(entry.value),
    };
    final ayahsMap = <AyahKey, AyahItem>{
      for (final ayah in pageData.ayahs) AyahKey(ayah.sura, ayah.aya): ayah,
    };
    return MushafPageLayout(
      pageNumber: pageData.pageNumber,
      aspectRatio: MushafHitTester.pageAspectRatio(pageData.pageNumber),
      segments: List<AyahLineRect>.unmodifiable(segments),
      segmentsByAyah: Map<AyahKey, List<AyahLineRect>>.unmodifiable(
        immutableGrouped,
      ),
      ayahsByKey: Map<AyahKey, AyahItem>.unmodifiable(ayahsMap),
    );
  }

  final int pageNumber;
  final double aspectRatio;
  final List<AyahLineRect> segments;
  final Map<AyahKey, List<AyahLineRect>> segmentsByAyah;
  final Map<AyahKey, AyahItem> ayahsByKey;

  List<AyahLineRect> segmentsFor(AyahKey key) =>
      segmentsByAyah[key] ?? const <AyahLineRect>[];

  AyahItem? ayahFor(AyahKey key) => ayahsByKey[key];
}

/// Bounded in-memory LRU cache (`maxEntries = 16`, < 50 KB RAM) holding parsed
/// [MushafPageLayout] geometries for `[P-5 .. P+5]` around the visible page
/// (Architecture Guide §1.4.3).
class MushafLayoutMemoryCache {
  MushafLayoutMemoryCache({this.maxEntries = 16});

  final int maxEntries;
  final LinkedHashMap<int, MushafPageLayout> _cache =
      LinkedHashMap<int, MushafPageLayout>();

  MushafPageLayout getOrBuild(MushafPageData pageData) {
    final p = pageData.pageNumber;
    final existing = _cache.remove(p);
    if (existing != null) {
      _cache[p] = existing;
      return existing;
    }
    final built = MushafPageLayout.fromPageData(pageData);
    _cache[p] = built;
    while (_cache.length > maxEntries) {
      _cache.remove(_cache.keys.first);
    }
    return built;
  }

  MushafPageLayout? peek(int pageNumber) {
    final hit = _cache.remove(pageNumber);
    if (hit != null) {
      _cache[pageNumber] = hit;
    }
    return hit;
  }

  void clear() => _cache.clear();
}

class _OpeningLineBand {
  const _OpeningLineBand({
    required this.yCenter,
    required this.halfHeight,
    required this.xLeft,
    required this.xRight,
  });

  final double yCenter;
  final double halfHeight;
  final double xLeft;
  final double xRight;
}

class _LineBox {
  const _LineBox({
    required this.xLeft,
    required this.xRight,
    required this.yTop,
    required this.yBottom,
  });

  final double xLeft;
  final double xRight;
  final double yTop;
  final double yBottom;
}

/// Production two-pass normalized `[0.0 .. 1.0]` coordinate mapper and hit-tester
/// for the 604-page KFGQPC 1441H Madinah Mushaf (Architecture Guide §2.2–2.3).
abstract final class MushafHitTester {
  /// Default Euclidean touch-slop tolerance in normalized Mushaf space
  /// (`0.025` ≈ ~1.5x inter-line gap / ~10–12dp on mobile viewports).
  static const double defaultTouchSlopNormalized = 0.025;

  /// Exact normalized inner 15-line text frame inside `756 x 1241` pages `3..604`.
  static const double _kStdFrameLeft = 0.0762;
  static const double _kStdFrameRight = 0.9238;
  static const double _kStdFrameTop = 0.0890;
  static const double _kStdFrameBottom = 0.9188;
  static const double _kStdRowHeight =
      (_kStdFrameBottom - _kStdFrameTop) / 15.0;

  /// Calibrated text-line bands inside the illuminated medallion of Page 1 (`p001`).
  static const Map<int, _OpeningLineBand> _kPage1Bands =
      <int, _OpeningLineBand>{
    2: _OpeningLineBand(
      yCenter: 0.313,
      halfHeight: 0.028,
      xLeft: 0.278,
      xRight: 0.722,
    ),
    3: _OpeningLineBand(
      yCenter: 0.372,
      halfHeight: 0.029,
      xLeft: 0.212,
      xRight: 0.788,
    ),
    4: _OpeningLineBand(
      yCenter: 0.439,
      halfHeight: 0.030,
      xLeft: 0.144,
      xRight: 0.856,
    ),
    5: _OpeningLineBand(
      yCenter: 0.505,
      halfHeight: 0.030,
      xLeft: 0.144,
      xRight: 0.856,
    ),
    6: _OpeningLineBand(
      yCenter: 0.568,
      halfHeight: 0.030,
      xLeft: 0.158,
      xRight: 0.842,
    ),
    7: _OpeningLineBand(
      yCenter: 0.639,
      halfHeight: 0.030,
      xLeft: 0.220,
      xRight: 0.780,
    ),
    8: _OpeningLineBand(
      yCenter: 0.706,
      halfHeight: 0.028,
      xLeft: 0.329,
      xRight: 0.671,
    ),
  };

  /// Calibrated text-line bands inside the illuminated medallion of Page 2 (`p002`).
  /// Band 1 (`y ~ 0.309`) is the decorative Basmala; `mushaf_layout.db` lines `3..8`
  /// map cleanly to the 6 verse lines of Al-Baqarah `1..5`.
  static const Map<int, _OpeningLineBand> _kPage2Bands =
      <int, _OpeningLineBand>{
    3: _OpeningLineBand(
      yCenter: 0.366,
      halfHeight: 0.030,
      xLeft: 0.212,
      xRight: 0.788,
    ),
    4: _OpeningLineBand(
      yCenter: 0.433,
      halfHeight: 0.030,
      xLeft: 0.144,
      xRight: 0.856,
    ),
    5: _OpeningLineBand(
      yCenter: 0.501,
      halfHeight: 0.030,
      xLeft: 0.144,
      xRight: 0.856,
    ),
    6: _OpeningLineBand(
      yCenter: 0.568,
      halfHeight: 0.030,
      xLeft: 0.158,
      xRight: 0.842,
    ),
    7: _OpeningLineBand(
      yCenter: 0.634,
      halfHeight: 0.030,
      xLeft: 0.220,
      xRight: 0.780,
    ),
    8: _OpeningLineBand(
      yCenter: 0.709,
      halfHeight: 0.028,
      xLeft: 0.310,
      xRight: 0.690,
    ),
  };

  /// Bundled transparent KFGQPC 1441H PNG asset path for Mushaf page `1..604`.
  static String pageAssetPath(int pageNumber) {
    final safe = pageNumber.clamp(1, 604);
    return 'assets/mushaf/p${safe.toString().padLeft(3, '0')}.png';
  }

  /// Canonical pixel aspect ratio (`width / height`) of the bundled Mushaf page:
  /// - Opening medallion pages 1 & 2: `583 / 800`
  /// - Standard 15-line pages 3..604: `756 / 1241`
  static double pageAspectRatio(int pageNumber) {
    if (pageNumber == 1 || pageNumber == 2) {
      return 583.0 / 800.0;
    }
    return 756.0 / 1241.0;
  }

  /// Computes the exact `BoxFit.contain` Mushaf content rectangle inside
  /// [viewportSize] (optionally inset by [padding]).
  static Rect computeContentRect(
    Size viewportSize, {
    int pageNumber = 3,
    double? aspectRatioOverride,
    EdgeInsets padding = EdgeInsets.zero,
  }) {
    final innerWidth = viewportSize.width - padding.horizontal;
    final innerHeight = viewportSize.height - padding.vertical;
    final aspect = aspectRatioOverride ?? pageAspectRatio(pageNumber);
    if (innerWidth <= 0 || innerHeight <= 0 || aspect <= 0) {
      return Rect.zero;
    }

    final viewportAspect = innerWidth / innerHeight;
    final double w;
    final double h;
    if (viewportAspect > aspect) {
      h = innerHeight;
      w = h * aspect;
    } else {
      w = innerWidth;
      h = w / aspect;
    }

    final left = padding.left + (innerWidth - w) * 0.5;
    final top = padding.top + (innerHeight - h) * 0.5;
    return Rect.fromLTWH(left, top, w, h);
  }

  /// Transforms a viewport-space tap [localTapPosition] through `inverse(transform)`
  /// and letterboxing into normalized `[0.0 .. 1.0]` Mushaf coordinates.
  static Offset? viewportToNormalized({
    required Offset localTapPosition,
    required Size viewportSize,
    required Matrix4 transform,
    int pageNumber = 3,
    double? aspectRatioOverride,
    EdgeInsets padding = EdgeInsets.zero,
  }) {
    final contentRect = computeContentRect(
      viewportSize,
      pageNumber: pageNumber,
      aspectRatioOverride: aspectRatioOverride,
      padding: padding,
    );
    if (contentRect.isEmpty) return null;

    final inverse = Matrix4.tryInvert(transform);
    if (inverse == null) return null;

    final untransformed = MatrixUtils.transformPoint(
      inverse,
      localTapPosition,
    );
    final nx = (untransformed.dx - contentRect.left) / contentRect.width;
    final ny = (untransformed.dy - contentRect.top) / contentRect.height;
    return Offset(nx, ny);
  }

  /// Resolves a viewport tap to an [AyahKey] using the Architecture Guide §2.3
  /// two-pass hit-testing strategy:
  /// - **Pass 1:** Exact rectangle inclusion (`< 0.01 ms`).
  /// - **Pass 2:** Nearest-segment Euclidean fallback within [maxToleranceNormalized]
  ///   so inter-line whitespace taps never miss, while outer border/header taps
  ///   return `null` cleanly to toggle reader chrome.
  static AyahKey? hitTest({
    required Offset localTapPosition,
    required Size viewportSize,
    required Matrix4 transform,
    required List<AyahLineRect> pageSegments,
    int pageNumber = 3,
    double? aspectRatioOverride,
    EdgeInsets padding = EdgeInsets.zero,
    double maxToleranceNormalized = defaultTouchSlopNormalized,
  }) {
    final norm = viewportToNormalized(
      localTapPosition: localTapPosition,
      viewportSize: viewportSize,
      transform: transform,
      pageNumber: pageNumber,
      aspectRatioOverride: aspectRatioOverride,
      padding: padding,
    );
    if (norm == null) return null;
    return hitTestNormalized(
      normPoint: norm,
      pageSegments: pageSegments,
      maxToleranceNormalized: maxToleranceNormalized,
    );
  }

  /// Two-pass normalized `[0.0 .. 1.0]` hit-tester against [pageSegments].
  static AyahKey? hitTestNormalized({
    required Offset normPoint,
    required List<AyahLineRect> pageSegments,
    double maxToleranceNormalized = defaultTouchSlopNormalized,
  }) {
    if (pageSegments.isEmpty) return null;

    final nx = normPoint.dx;
    final ny = normPoint.dy;

    // Reject taps clearly in the letterbox or outer decorative frame margins.
    if (nx < -maxToleranceNormalized ||
        nx > 1.0 + maxToleranceNormalized ||
        ny < -maxToleranceNormalized ||
        ny > 1.0 + maxToleranceNormalized) {
      return null;
    }

    // Pass 1: Exact segment inclusion.
    for (final seg in pageSegments) {
      if (seg.contains(nx, ny)) {
        return seg.key;
      }
    }

    // Pass 2: Nearest-neighbor Euclidean fallback within touch-slop tolerance.
    AyahLineRect? closest;
    var bestDist = maxToleranceNormalized;
    for (final seg in pageSegments) {
      final d = seg.distanceTo(nx, ny);
      if (d < bestDist) {
        bestDist = d;
        closest = seg;
      }
    }
    return closest?.key;
  }

  /// Builds ordered, non-overlapping normalized [AyahLineRect] segments for every
  /// verse run on [pageData]. Uses pixel-exact precomputed boxes from
  /// `mushaf_ayah_box` (calibrated directly from `p001..p604.png`) when present,
  /// with heuristic fallback for synthetic/in-memory pages.
  static List<AyahLineRect> buildPageSegments(MushafPageData pageData) {
    if (pageData.ayahBoxes.isNotEmpty) {
      return [
        for (final b in pageData.ayahBoxes)
          AyahLineRect(
            surah: b.sura,
            ayah: b.aya,
            lineNumber: b.lineNumber,
            minX: b.minX,
            minY: b.minY,
            maxX: b.maxX,
            maxY: b.maxY,
          ),
      ];
    }
    final out = <AyahLineRect>[];
    final sortedLines = pageData.tokensByLine.keys.toList()..sort();
    for (final lineNum in sortedLines) {
      final tokens = pageData.tokensByLine[lineNum];
      if (tokens == null || tokens.isEmpty) continue;
      out.addAll(_buildSegmentsForLine(pageData, lineNum, tokens));
    }
    return out;
  }

  static double _tokenVisualWeight(MushafToken token) {
    if (token.isAyahEnd) return 2.8;
    var baseLetters = 0;
    for (final cp in token.textUthmani.runes) {
      final isCombining = (cp >= 0x064B && cp <= 0x065F) ||
          cp == 0x0670 ||
          (cp >= 0x06D6 && cp <= 0x06ED) ||
          cp == 0x0640;
      if (!isCombining && cp != 0x0020) {
        baseLetters++;
      }
    }
    return baseLetters.clamp(1, 14) + 1.3;
  }

  static _LineBox? _resolveLineBox(
    MushafPageData pageData,
    int lineNumber,
    List<MushafToken> tokens,
    double totalWeight,
  ) {
    if (pageData.pageNumber == 1) {
      final b = _kPage1Bands[lineNumber];
      if (b == null) return null;
      return _LineBox(
        xLeft: b.xLeft,
        xRight: b.xRight,
        yTop: b.yCenter - b.halfHeight,
        yBottom: b.yCenter + b.halfHeight,
      );
    }
    if (pageData.pageNumber == 2) {
      final b = _kPage2Bands[lineNumber];
      if (b == null) return null;
      return _LineBox(
        xLeft: b.xLeft,
        xRight: b.xRight,
        yTop: b.yCenter - b.halfHeight,
        yBottom: b.yCenter + b.halfHeight,
      );
    }

    if (lineNumber < 1 || lineNumber > 15) return null;
    final yTop = _kStdFrameTop + (lineNumber - 1) * _kStdRowHeight;
    final yBottom = yTop + _kStdRowHeight;

    // Detect short centered closing lines (e.g., closing line of a short surah).
    final isNextLineEmptyOrHeader =
        !pageData.tokensByLine.containsKey(lineNumber + 1);
    final isShortCentered = (tokens.length <= 5 && totalWeight < 26.0) ||
        (isNextLineEmptyOrHeader && tokens.length <= 6 && totalWeight < 32.0);

    if (!isShortCentered) {
      return _LineBox(
        xLeft: _kStdFrameLeft,
        xRight: _kStdFrameRight,
        yTop: yTop,
        yBottom: yBottom,
      );
    }

    final fullWidth = _kStdFrameRight - _kStdFrameLeft;
    final spanFraction = (totalWeight / 38.0).clamp(0.28, 1.0);
    final usedWidth = fullWidth * spanFraction;
    const center = (_kStdFrameLeft + _kStdFrameRight) * 0.5;
    return _LineBox(
      xLeft: center - usedWidth * 0.5,
      xRight: center + usedWidth * 0.5,
      yTop: yTop,
      yBottom: yBottom,
    );
  }

  static List<AyahLineRect> _buildSegmentsForLine(
    MushafPageData pageData,
    int lineNumber,
    List<MushafToken> tokens,
  ) {
    final weights = <double>[
      for (final t in tokens) _tokenVisualWeight(t),
    ];
    final totalWeight = weights.fold<double>(0.0, (a, b) => a + b);
    if (totalWeight <= 0) return const <AyahLineRect>[];

    final box = _resolveLineBox(pageData, lineNumber, tokens, totalWeight);
    if (box == null) return const <AyahLineRect>[];

    final lineWidth = box.xRight - box.xLeft;
    final vInset = (box.yBottom - box.yTop) * 0.05;
    final yTop = box.yTop + vInset;
    final yBottom = box.yBottom - vInset;

    final segments = <AyahLineRect>[];
    var cursorFromRight = 0.0;
    var runSura = tokens.first.sura;
    var runAya = tokens.first.aya;
    var runStartRight = 0.0;

    for (var i = 0; i < tokens.length; i++) {
      final t = tokens[i];
      final wFrac = weights[i] / totalWeight;
      if (t.sura != runSura || t.aya != runAya) {
        final segRight = box.xRight - runStartRight * lineWidth;
        final segLeft = box.xRight - cursorFromRight * lineWidth;
        segments.add(
          AyahLineRect(
            surah: runSura,
            ayah: runAya,
            lineNumber: lineNumber,
            minX: segLeft,
            minY: yTop,
            maxX: segRight,
            maxY: yBottom,
          ),
        );
        runSura = t.sura;
        runAya = t.aya;
        runStartRight = cursorFromRight;
      }
      cursorFromRight += wFrac;
    }

    final segRight = box.xRight - runStartRight * lineWidth;
    final segLeft = box.xRight - cursorFromRight * lineWidth;
    segments.add(
      AyahLineRect(
        surah: runSura,
        ayah: runAya,
        lineNumber: lineNumber,
        minX: segLeft,
        minY: yTop,
        maxX: segRight,
        maxY: yBottom,
      ),
    );

    return segments;
  }
}
