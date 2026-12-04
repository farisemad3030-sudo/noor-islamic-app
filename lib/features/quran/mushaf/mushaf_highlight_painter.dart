import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import 'mushaf_hit_tester.dart';
import 'mushaf_theme.dart';

/// Immutable reactive payload for Layer 1 of the Mushaf 4-Layer Canvas.
/// Equality checks ensure [MushafHighlightPainter] repaints ONLY when an active
/// verse or bookmark set genuinely changes — never on 30–50ms raw audio clock ticks.
@immutable
class HighlightOverlayState {
  const HighlightOverlayState({
    this.activeAudioAyah,
    this.userSelectedAyah,
    this.bookmarkedAyahs = const <AyahKey>{},
  });

  static const empty = HighlightOverlayState();

  final AyahKey? activeAudioAyah;
  final AyahKey? userSelectedAyah;
  final Set<AyahKey> bookmarkedAyahs;

  bool get isEmpty =>
      activeAudioAyah == null &&
      userSelectedAyah == null &&
      bookmarkedAyahs.isEmpty;

  HighlightOverlayState copyWith({
    AyahKey? activeAudioAyah,
    bool clearActiveAudio = false,
    AyahKey? userSelectedAyah,
    bool clearUserSelected = false,
    Set<AyahKey>? bookmarkedAyahs,
  }) {
    return HighlightOverlayState(
      activeAudioAyah:
          clearActiveAudio ? null : (activeAudioAyah ?? this.activeAudioAyah),
      userSelectedAyah: clearUserSelected
          ? null
          : (userSelectedAyah ?? this.userSelectedAyah),
      bookmarkedAyahs: bookmarkedAyahs ?? this.bookmarkedAyahs,
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is HighlightOverlayState &&
        other.activeAudioAyah == activeAudioAyah &&
        other.userSelectedAyah == userSelectedAyah &&
        setEquals(other.bookmarkedAyahs, bookmarkedAyahs);
  }

  @override
  int get hashCode => Object.hash(
        activeAudioAyah,
        userSelectedAyah,
        Object.hashAllUnordered(bookmarkedAyahs),
      );
}

/// Layer 1 [CustomPainter] of the 4-Layer Mushaf Compositing Stack
/// (Architecture Guide §1.2 & §4.2).
///
/// Key guarantees:
/// 1. Subscribes directly to [stateListenable] via `super(repaint: stateListenable)`
///    so audio read-along transitions repaint **ONLY Layer 1** in `< 0.2 ms` while
///    Layer 3 (Calligraphy Ink) and Layer 2 (Chrome) remain untouched in GPU memory.
/// 2. Merges multi-line verse runs via `Path.combine(PathOperation.union, ...)` so
///    semi-transparent fills render with 100% uniform opacity and zero staircase seams.
class MushafHighlightPainter extends CustomPainter {
  MushafHighlightPainter({
    required this.pageNumber,
    required this.layout,
    required this.stateListenable,
    required this.theme,
    this.padding = EdgeInsets.zero,
  }) : super(repaint: stateListenable);

  final int pageNumber;
  final MushafPageLayout? layout;
  final ValueListenable<HighlightOverlayState> stateListenable;
  final MushafThemeData theme;
  final EdgeInsets padding;

  /// Combines all horizontal line segments of an Ayah on [contentRect] into a
  /// single seamless vector [Path] using `PathOperation.union`.
  static Path? buildUnifiedAyahPath({
    required List<AyahLineRect> segments,
    required Rect contentRect,
  }) {
    if (segments.isEmpty || contentRect.isEmpty) return null;

    final cornerRadius = Radius.circular(
      (contentRect.width * 0.011).clamp(4.0, 10.0),
    );
    final padX = contentRect.width * 0.0045;
    // Bridges the 0.55% inter-line inset when a multi-line Ayah wraps across
    // consecutive lines so PathOperation.union fuses them into one polygon.
    final padY = contentRect.height * 0.0032;

    Path? unifiedPath;
    for (final seg in segments) {
      final r = seg.toCanvasRect(contentRect);
      final inflated = Rect.fromLTRB(
        r.left - padX,
        r.top - padY,
        r.right + padX,
        r.bottom + padY,
      );
      final rrectPath = Path()
        ..addRRect(RRect.fromRectAndRadius(inflated, cornerRadius));

      unifiedPath = unifiedPath == null
          ? rrectPath
          : Path.combine(PathOperation.union, unifiedPath, rrectPath);
    }
    return unifiedPath;
  }

  @override
  void paint(Canvas canvas, Size size) {
    final activeLayout = layout;
    if (activeLayout == null || size.isEmpty) return;

    final state = stateListenable.value;
    if (state.isEmpty) return;

    final contentRect = MushafHitTester.computeContentRect(
      size,
      pageNumber: pageNumber,
      aspectRatioOverride: activeLayout.aspectRatio,
      padding: padding,
    );
    if (contentRect.isEmpty) return;

    // 1. Persistent subtle bookmark highlights (lowest priority, no double-alpha overlap)
    if (state.bookmarkedAyahs.isNotEmpty) {
      for (final bm in state.bookmarkedAyahs) {
        if (bm == state.activeAudioAyah || bm == state.userSelectedAyah) {
          continue;
        }
        _paintAyah(
          canvas: canvas,
          contentRect: contentRect,
          segments: activeLayout.segmentsFor(bm),
          fillColor: theme.bookmarkHighlightFill,
          strokeColor: null,
        );
      }
    }

    // 2. User-tapped selection highlight
    final selected = state.userSelectedAyah;
    if (selected != null && selected != state.activeAudioAyah) {
      _paintAyah(
        canvas: canvas,
        contentRect: contentRect,
        segments: activeLayout.segmentsFor(selected),
        fillColor: theme.selectionHighlightFill,
        strokeColor: theme.selectionHighlightStroke,
      );
    }

    // 3. Real-time audio recitation highlight (highest visual priority)
    final recited = state.activeAudioAyah;
    if (recited != null) {
      _paintAyah(
        canvas: canvas,
        contentRect: contentRect,
        segments: activeLayout.segmentsFor(recited),
        fillColor: theme.audioHighlightFill,
        strokeColor: theme.audioHighlightStroke,
      );
    }
  }

  void _paintAyah({
    required Canvas canvas,
    required Rect contentRect,
    required List<AyahLineRect> segments,
    required Color fillColor,
    required Color? strokeColor,
  }) {
    final path = buildUnifiedAyahPath(
      segments: segments,
      contentRect: contentRect,
    );
    if (path == null) return;

    final fillPaint = Paint()
      ..color = fillColor
      ..style = PaintingStyle.fill
      ..isAntiAlias = true;
    canvas.drawPath(path, fillPaint);

    if (strokeColor != null) {
      final strokePaint = Paint()
        ..color = strokeColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.9
        ..isAntiAlias = true;
      canvas.drawPath(path, strokePaint);
    }
  }

  @override
  bool shouldRepaint(covariant MushafHighlightPainter oldDelegate) {
    return oldDelegate.pageNumber != pageNumber ||
        !identical(oldDelegate.layout, layout) ||
        oldDelegate.stateListenable != stateListenable ||
        oldDelegate.theme.mode != theme.mode ||
        oldDelegate.padding != padding;
  }
}
