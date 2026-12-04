import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_colors.dart';
import '../quran_models.dart';
import 'mushaf_highlight_painter.dart';
import 'mushaf_hit_tester.dart';
import 'mushaf_theme.dart';
import 'mushaf_themed_page_image.dart';

/// Production 4-Layer Compositing Stack for a single KFGQPC 1441H Mushaf page
/// (Architecture Guide §1.2):
///
/// - **Layer 0 (Paper Canvas):** Solid theme paper color (`#FBF8F0` / `#F4EAD5` / `#0A1712` / `#121212`).
/// - **Layer 1 (Dynamic Overlays — BEHIND INK):** Isolated [RepaintBoundary] +
///   [MushafHighlightPainter] driven by [highlightListenable] so audio highlights
///   never muddy calligraphy strokes and never trigger ink/chrome repaints.
/// - **Layer 2 (Decorative Chrome):** Subtle margin bookmark indicator ribbons
///   aligned to bookmarked verses on the page.
/// - **Layer 3 (Calligraphy Ink Layer — ON TOP):** Bundled transparent KFGQPC 1441H
///   page artwork wrapped in its own [RepaintBoundary] so GPU texture tiles stay
///   cached across highlight updates and page-flip transforms. Non-day themes
///   recolor the tiny PNG `PLTE` palette on CPU via [MushafThemedPageImage] so
///   zero GPU `ColorFilter.matrix` or offscreen `saveLayer` is ever needed.
class MushafPageCanvas extends StatelessWidget {
  const MushafPageCanvas({
    super.key,
    required this.pageNumber,
    required this.layout,
    required this.theme,
    required this.highlightListenable,
    this.contentPadding = const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
  });

  final int pageNumber;
  final MushafPageLayout? layout;
  final MushafThemeData theme;
  final ValueListenable<HighlightOverlayState> highlightListenable;
  final EdgeInsets contentPadding;

  /// Returns the hardware-independent [ImageProvider] for [pageNumber] under
  /// [theme], suitable for both rendering and `precacheImage` pre-warming.
  ///
  /// Uses [MushafThemedPageImage] across ALL 4 themes (including Day mode) so
  /// bundled indexed PNGs bypass Android's `ImageDecoder` completely and never
  /// suffer RGB inversion on MediaTek / Android 15 / HyperOS devices.
  static ImageProvider<Object> imageProviderFor(
    int pageNumber,
    MushafThemeData theme,
  ) {
    final assetPath = MushafHitTester.pageAssetPath(pageNumber);
    return MushafThemedPageImage(
      assetPath: assetPath,
      targetInk: theme.artworkTargetInk,
      targetOrnament: theme.artworkTargetOrnament,
    );
  }

  @override
  Widget build(BuildContext context) {
    final Widget inkLayer = Image(
      image: imageProviderFor(pageNumber, theme),
      fit: BoxFit.contain,
      filterQuality: FilterQuality.medium,
      gaplessPlayback: true,
      errorBuilder: (context, error, stackTrace) {
        return Center(
          child: Text(
            'تعذّر عرض صفحة ${toArabicDigits(pageNumber)}',
            style: TextStyle(color: theme.chromeFg),
          ),
        );
      },
    );

    return ColoredBox(
      // Layer 0: Paper Canvas
      color: theme.paperBg,
      child: Stack(
        fit: StackFit.expand,
        children: [
          // Layer 1: Dynamic Highlight Underlay (strictly behind Layer 3 ink!)
          RepaintBoundary(
            child: CustomPaint(
              painter: MushafHighlightPainter(
                pageNumber: pageNumber,
                layout: layout,
                stateListenable: highlightListenable,
                theme: theme,
                padding: contentPadding,
              ),
              child: const SizedBox.expand(),
            ),
          ),

          // Layer 2: Decorative Bookmark Margin Chrome
          RepaintBoundary(
            child: IgnorePointer(
              child: CustomPaint(
                painter: _MushafBookmarkMarginPainter(
                  pageNumber: pageNumber,
                  layout: layout,
                  stateListenable: highlightListenable,
                  padding: contentPadding,
                ),
                child: const SizedBox.expand(),
              ),
            ),
          ),

          // Layer 3: Crisp KFGQPC 1441H Calligraphy Ink Layer on top
          RepaintBoundary(
            child: IgnorePointer(
              child: Padding(
                padding: contentPadding,
                child: inkLayer,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Layer 2 subtle gold bookmark ribbon marker painted in the outer margin
/// alongside the starting line of any bookmarked Ayah on the page.
class _MushafBookmarkMarginPainter extends CustomPainter {
  _MushafBookmarkMarginPainter({
    required this.pageNumber,
    required this.layout,
    required this.stateListenable,
    required this.padding,
  }) : super(repaint: stateListenable);

  final int pageNumber;
  final MushafPageLayout? layout;
  final ValueListenable<HighlightOverlayState> stateListenable;
  final EdgeInsets padding;

  @override
  void paint(Canvas canvas, Size size) {
    final activeLayout = layout;
    final bookmarks = stateListenable.value.bookmarkedAyahs;
    if (activeLayout == null || bookmarks.isEmpty || size.isEmpty) return;

    final contentRect = MushafHitTester.computeContentRect(
      size,
      pageNumber: pageNumber,
      aspectRatioOverride: activeLayout.aspectRatio,
      padding: padding,
    );
    if (contentRect.isEmpty) return;

    final paint = Paint()
      ..color = AppColors.goldPrimary.withValues(alpha: 0.88)
      ..style = PaintingStyle.fill
      ..isAntiAlias = true;

    final drawnLines = <int>{};
    for (final key in bookmarks) {
      final segs = activeLayout.segmentsFor(key);
      if (segs.isEmpty) continue;
      final firstSeg = segs.first;
      if (!drawnLines.add(firstSeg.lineNumber)) continue;

      final lineRect = firstSeg.toCanvasRect(contentRect);
      final ribbonW = (contentRect.width * 0.013).clamp(4.0, 8.0);
      final ribbonH = (lineRect.height * 0.58).clamp(10.0, 22.0);
      final x = (contentRect.right - ribbonW * 1.4).clamp(
        0.0,
        size.width - ribbonW,
      );
      final y = lineRect.top + (lineRect.height - ribbonH) * 0.5;

      final path = Path()
        ..moveTo(x, y)
        ..lineTo(x + ribbonW, y)
        ..lineTo(x + ribbonW, y + ribbonH)
        ..lineTo(x + ribbonW * 0.5, y + ribbonH * 0.76)
        ..lineTo(x, y + ribbonH)
        ..close();
      canvas.drawPath(path, paint);
    }
  }

  @override
  bool shouldRepaint(covariant _MushafBookmarkMarginPainter oldDelegate) {
    return oldDelegate.pageNumber != pageNumber ||
        !identical(oldDelegate.layout, layout) ||
        oldDelegate.stateListenable != stateListenable ||
        oldDelegate.padding != padding;
  }
}
