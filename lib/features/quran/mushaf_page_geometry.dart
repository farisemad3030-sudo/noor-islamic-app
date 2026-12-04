import 'package:material_ui/material_ui.dart';

import 'mushaf/mushaf_hit_tester.dart';
import 'mushaf/mushaf_theme.dart';
import 'quran_models.dart';

export 'mushaf/mushaf_hit_tester.dart';
export 'mushaf/mushaf_theme.dart';

/// Official KFGQPC 1441H transparent PNG asset path for Mushaf page `1..604`.
String mushafPageAssetPath(int pageNumber) =>
    MushafHitTester.pageAssetPath(pageNumber);

/// Pixel aspect ratio (`width / height`) of the bundled transparent PNG pages.
double mushafPageAspectRatio(int pageNumber) =>
    MushafHitTester.pageAspectRatio(pageNumber);

/// GPU 4x5 ColorFilter matrix for Noor's Deep Emerald Night Mode (`#0A1712`).
final ColorFilter kNightMushafColorFilter =
    MushafThemeData.nightEmerald.artworkColorFilter!;

/// Computes the exact `BoxFit.contain` image rectangle inside [containerSize].
Rect computeFittedImageRect(Size containerSize, double aspectRatio) {
  return MushafHitTester.computeContentRect(
    containerSize,
    aspectRatioOverride: aspectRatio,
  );
}

/// Computes normalized (`0..1` in image space) highlight rectangles covering
/// every line segment of `(sura, aya)` present on [pageData].
List<Rect> computeAyahHighlightRects({
  required MushafPageData pageData,
  required int sura,
  required int aya,
}) {
  final target = AyahKey(sura, aya);
  return MushafHitTester.buildPageSegments(pageData)
      .where((seg) => seg.key == target)
      .map((seg) => seg.toNormalizedRect())
      .toList(growable: false);
}

/// Two-pass normalized hit-tester delegating to [MushafHitTester.hitTestNormalized].
(int, int)? hitTestAyahAtNormalizedPoint({
  required MushafPageData pageData,
  required Offset normPoint,
}) {
  final segments = MushafHitTester.buildPageSegments(pageData);
  final hit = MushafHitTester.hitTestNormalized(
    normPoint: normPoint,
    pageSegments: segments,
  );
  return hit?.tuple;
}
