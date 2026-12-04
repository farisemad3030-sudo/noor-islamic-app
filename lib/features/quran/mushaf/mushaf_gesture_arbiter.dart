import 'dart:ui' show lerpDouble;

import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../quran_models.dart';
import 'mushaf_hit_tester.dart';
import 'mushaf_theme.dart';

/// Critically-damped smooth page physics for the 604-page RTL Mushaf [PageView]
/// so light thumb flicks glide effortlessly without harsh snapping or bounce.
class SmoothMushafPagePhysics extends PageScrollPhysics {
  const SmoothMushafPagePhysics({super.parent});

  @override
  SmoothMushafPagePhysics applyTo(ScrollPhysics? ancestor) {
    return SmoothMushafPagePhysics(parent: buildParent(ancestor));
  }

  @override
  SpringDescription get spring => SpringDescription.withDampingRatio(
        mass: 1.0,
        stiffness: 195.0,
        ratio: 1.0,
      );

  @override
  double get minFlingVelocity => 120.0;
}

/// Custom scale recognizer that immediately yields 1-finger horizontal drags to
/// the parent [PageView] when at `1.0x` zoom, while seamlessly capturing 2-finger
/// pinch-to-zoom from `1.0x` and 1-finger panning when zoomed (`> 1.02x`).
class _MushafScaleRecognizer extends ScaleGestureRecognizer {
  _MushafScaleRecognizer({required this.allowSingleFingerPan});

  bool allowSingleFingerPan;
  final Map<int, Offset> _downPositions = <int, Offset>{};

  @override
  void addAllowedPointer(PointerDownEvent event) {
    _downPositions[event.pointer] = event.position;
    super.addAllowedPointer(event);
  }

  @override
  void handleEvent(PointerEvent event) {
    if (event is PointerUpEvent || event is PointerCancelEvent) {
      _downPositions.remove(event.pointer);
    } else if (event is PointerMoveEvent &&
        !allowSingleFingerPan &&
        _downPositions.length == 1) {
      final start = _downPositions[event.pointer];
      if (start != null &&
          (event.position - start).distance > kTouchSlop * 0.6) {
        resolve(GestureDisposition.rejected);
        return;
      }
    }
    super.handleEvent(event);
  }

  @override
  void didStopTrackingLastPointer(int pointer) {
    _downPositions.clear();
    super.didStopTrackingLastPointer(pointer);
  }
}

/// Conflict-free Gesture Arbiter for a single Mushaf page
/// (Architecture Guide §6.1):
///
/// 1. **Multi-Pointer Lock:** Locks parent [PageView] the instant `pointerCount >= 2`
///    (via raw [Listener] before GestureArena) so angled 2-finger pinches never shift pages.
/// 2. **Scale Lock:** Keeps [PageView] locked whenever `scale > 1.02` so 1-finger drags
///    pan smoothly across the zoomed calligraphy.
/// 3. **Micro-Zoom Snap:** Automatically snaps `1.00..1.025x` release states back to exact
///    `1.0x` and unlocks the [PageView].
/// 4. **Focal Double-Tap Zoom (`1.0x <-> 2.2x`):** Smooth `220ms` [Curves.easeOutCubic]
///    zoom anchored directly under the tapped focal point, using a fast `180ms` tap
///    arbiter so single-tap Ayah selection remains snappy and responsive.
class MushafGestureArbiter extends StatefulWidget {
  const MushafGestureArbiter({
    super.key,
    required this.pageNumber,
    required this.layout,
    required this.theme,
    required this.externalZoomScale,
    required this.onPagerLockChanged,
    required this.onExternalZoomReset,
    required this.onAyahTapped,
    required this.onToggleChrome,
    required this.child,
    this.contentPadding = const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
  });

  final int pageNumber;
  final MushafPageLayout? layout;
  final MushafThemeData theme;
  final double externalZoomScale;
  final ValueChanged<bool> onPagerLockChanged;
  final VoidCallback onExternalZoomReset;
  final ValueChanged<AyahKey> onAyahTapped;
  final VoidCallback onToggleChrome;
  final Widget child;
  final EdgeInsets contentPadding;

  static const double zoomLockThreshold = 1.02;
  static const double doubleTapTargetScale = 2.2;
  static const double maxZoomScale = 3.2;

  @override
  State<MushafGestureArbiter> createState() => _MushafGestureArbiterState();
}

class _MushafGestureArbiterState extends State<MushafGestureArbiter>
    with SingleTickerProviderStateMixin {
  Size _viewportSize = Size.zero;
  double _scale = 1.0;
  Offset _offset = Offset.zero;

  double _gestureStartScale = 1.0;
  Offset _gestureStartOffset = Offset.zero;
  Offset _gestureStartFocalScene = Offset.zero;

  int _activePointers = 0;
  bool _lastReportedLock = false;

  // Zero-delay (< 16 ms) single-tap + monotonic PointerEvent.timeStamp double-tap zoom
  Offset? _lastTapLocalPos;
  Duration? _lastTapTimeStamp;
  Offset? _pointerDownPos;
  bool _pointerMovedBeyondTap = false;
  bool _hadMultiTouchInSequence = false;

  late final AnimationController _zoomAnimController;
  double _animFromScale = 1.0;
  double _animToScale = 1.0;
  Offset _animFromOffset = Offset.zero;
  Offset _animToOffset = Offset.zero;

  static const Duration _kDoubleTapWindow = Duration(milliseconds: 250);
  static const double _kDoubleTapSlop = 36.0;

  @override
  void initState() {
    super.initState();
    _zoomAnimController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 220),
    )..addListener(_onZoomAnimationTick);
  }

  @override
  void didUpdateWidget(covariant MushafGestureArbiter oldWidget) {
    super.didUpdateWidget(oldWidget);
    if ((oldWidget.externalZoomScale - widget.externalZoomScale).abs() > 0.005) {
      _animateZoomTo(
        targetScale: widget.externalZoomScale,
        focalViewportPoint: _viewportSize.center(Offset.zero),
      );
    }
  }

  @override
  void dispose() {
    _zoomAnimController.dispose();
    super.dispose();
  }

  Matrix4 get _currentTransform => Matrix4.identity()
    ..setEntry(0, 0, _scale)
    ..setEntry(1, 1, _scale)
    ..setEntry(0, 3, _offset.dx)
    ..setEntry(1, 3, _offset.dy);

  Offset _clampOffset(Offset raw, double scale) {
    if (scale <= 1.005 || _viewportSize.isEmpty) return Offset.zero;
    final minX = -_viewportSize.width * (scale - 1.0);
    final minY = -_viewportSize.height * (scale - 1.0);
    return Offset(
      raw.dx.clamp(minX, 0.0),
      raw.dy.clamp(minY, 0.0),
    );
  }

  void _syncPagerLock() {
    final shouldLock = _activePointers >= 2 ||
        _scale > MushafGestureArbiter.zoomLockThreshold ||
        widget.externalZoomScale > MushafGestureArbiter.zoomLockThreshold;
    if (_lastReportedLock != shouldLock) {
      _lastReportedLock = shouldLock;
      widget.onPagerLockChanged(shouldLock);
    }
  }

  void _onZoomAnimationTick() {
    final t = Curves.easeOutCubic.transform(_zoomAnimController.value);
    final nextScale = lerpDouble(_animFromScale, _animToScale, t) ?? 1.0;
    final nextOffset =
        Offset.lerp(_animFromOffset, _animToOffset, t) ?? Offset.zero;
    setState(() {
      _scale = nextScale;
      _offset = _clampOffset(nextOffset, nextScale);
    });
    _syncPagerLock();
  }

  void _animateZoomTo({
    required double targetScale,
    required Offset focalViewportPoint,
  }) {
    final clampedTarget = targetScale.clamp(
      1.0,
      MushafGestureArbiter.maxZoomScale,
    );
    final Offset targetOffset;
    if (clampedTarget <= MushafGestureArbiter.zoomLockThreshold) {
      targetOffset = Offset.zero;
    } else {
      // Scene coordinate under focalViewportPoint before zoom change:
      final sceneFocal = (focalViewportPoint - _offset) / _scale;
      final rawOffset = focalViewportPoint - sceneFocal * clampedTarget;
      targetOffset = _clampOffset(rawOffset, clampedTarget);
    }

    _animFromScale = _scale;
    _animToScale =
        clampedTarget <= MushafGestureArbiter.zoomLockThreshold ? 1.0 : clampedTarget;
    _animFromOffset = _offset;
    _animToOffset = targetOffset;
    _zoomAnimController.forward(from: 0.0);
  }

  void _handleDoubleTapAt(Offset focalLocalPosition) {
    if (_scale > MushafGestureArbiter.zoomLockThreshold) {
      _animateZoomTo(targetScale: 1.0, focalViewportPoint: focalLocalPosition);
      widget.onExternalZoomReset();
    } else {
      _animateZoomTo(
        targetScale: MushafGestureArbiter.doubleTapTargetScale,
        focalViewportPoint: focalLocalPosition,
      );
    }
  }

  void _dispatchResolvedSingleTap(Offset localPosition) {
    if (!mounted) return;
    final activeLayout = widget.layout;
    if (activeLayout == null || _viewportSize.isEmpty) {
      widget.onToggleChrome();
      return;
    }

    final hit = MushafHitTester.hitTest(
      localTapPosition: localPosition,
      viewportSize: _viewportSize,
      transform: _currentTransform,
      pageSegments: activeLayout.segments,
      pageNumber: widget.pageNumber,
      aspectRatioOverride: activeLayout.aspectRatio,
      padding: widget.contentPadding,
    );

    if (hit != null) {
      HapticFeedback.selectionClick();
      widget.onAyahTapped(hit);
    } else {
      widget.onToggleChrome();
    }
  }

  void _onPointerDown(PointerDownEvent event) {
    _activePointers++;
    if (_activePointers == 1) {
      _pointerDownPos = event.localPosition;
      _pointerMovedBeyondTap = false;
      _hadMultiTouchInSequence = false;
    } else {
      _hadMultiTouchInSequence = true;
      _lastTapLocalPos = null;
      _lastTapTimeStamp = null;
    }
    _syncPagerLock();
  }

  void _onPointerMove(PointerMoveEvent event) {
    final start = _pointerDownPos;
    if (start != null &&
        !_pointerMovedBeyondTap &&
        (event.localPosition - start).distance > kTouchSlop) {
      _pointerMovedBeyondTap = true;
      _lastTapLocalPos = null;
      _lastTapTimeStamp = null;
    }
  }

  void _onPointerUp(PointerUpEvent event) {
    _activePointers = (_activePointers - 1).clamp(0, 10);
    _syncPagerLock();

    if (_activePointers == 0 &&
        !_hadMultiTouchInSequence &&
        !_pointerMovedBeyondTap) {
      final pos = event.localPosition;
      final prevPos = _lastTapLocalPos;
      final prevTime = _lastTapTimeStamp;

      if (prevPos != null &&
          prevTime != null &&
          (event.timeStamp - prevTime) <= _kDoubleTapWindow &&
          (pos - prevPos).distance <= _kDoubleTapSlop) {
        _lastTapLocalPos = null;
        _lastTapTimeStamp = null;
        _handleDoubleTapAt(pos);
        return;
      }

      _lastTapLocalPos = pos;
      _lastTapTimeStamp = event.timeStamp;
      _dispatchResolvedSingleTap(pos);
    }
  }

  void _onPointerCancel(PointerCancelEvent event) {
    _activePointers = (_activePointers - 1).clamp(0, 10);
    _pointerMovedBeyondTap = true;
    _lastTapLocalPos = null;
    _lastTapTimeStamp = null;
    _syncPagerLock();
  }

  void _onScaleStart(ScaleStartDetails details) {
    _zoomAnimController.stop();
    _gestureStartScale = _scale;
    _gestureStartOffset = _offset;
    _gestureStartFocalScene =
        (details.localFocalPoint - _gestureStartOffset) / _gestureStartScale;
  }

  void _onScaleUpdate(ScaleUpdateDetails details) {
    final nextScale = (_gestureStartScale * details.scale).clamp(
      1.0,
      MushafGestureArbiter.maxZoomScale,
    );
    final rawOffset =
        details.localFocalPoint - _gestureStartFocalScene * nextScale;
    final nextOffset = _clampOffset(rawOffset, nextScale);

    if ((nextScale - _scale).abs() > 0.002 ||
        (nextOffset - _offset).distance > 0.4) {
      setState(() {
        _scale = nextScale;
        _offset = nextOffset;
      });
      _syncPagerLock();
    }
  }

  void _onScaleEnd(ScaleEndDetails details) {
    if (_scale <= 1.025) {
      setState(() {
        _scale = 1.0;
        _offset = Offset.zero;
      });
      _syncPagerLock();
    }
  }

  @override
  Widget build(BuildContext context) {
    final showResetPill = _scale > 1.04 || widget.externalZoomScale > 1.02;

    return LayoutBuilder(
      builder: (context, constraints) {
        final nextSize = Size(constraints.maxWidth, constraints.maxHeight);
        if (_viewportSize != nextSize) {
          _viewportSize = nextSize;
          if (widget.externalZoomScale > 1.02 &&
              (_scale - widget.externalZoomScale).abs() > 0.02) {
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (mounted) {
                _animateZoomTo(
                  targetScale: widget.externalZoomScale,
                  focalViewportPoint: _viewportSize.center(Offset.zero),
                );
              }
            });
          }
        }

        return Stack(
          fit: StackFit.expand,
          children: [
            Listener(
              behavior: HitTestBehavior.opaque,
              onPointerDown: _onPointerDown,
              onPointerMove: _onPointerMove,
              onPointerUp: _onPointerUp,
              onPointerCancel: _onPointerCancel,
              child: RawGestureDetector(
                behavior: HitTestBehavior.opaque,
                gestures: <Type, GestureRecognizerFactory>{
                  _MushafScaleRecognizer:
                      GestureRecognizerFactoryWithHandlers<_MushafScaleRecognizer>(
                    () => _MushafScaleRecognizer(
                      allowSingleFingerPan:
                          _scale > MushafGestureArbiter.zoomLockThreshold,
                    ),
                    (_MushafScaleRecognizer instance) {
                      instance
                        ..allowSingleFingerPan =
                            _scale > MushafGestureArbiter.zoomLockThreshold
                        ..onStart = _onScaleStart
                        ..onUpdate = _onScaleUpdate
                        ..onEnd = _onScaleEnd;
                    },
                  ),
                },
                child: ClipRect(
                  child: Transform(
                    transform: _currentTransform,
                    child: widget.child,
                  ),
                ),
              ),
            ),

            // Floating zoom indicator & 1-tap reset pill
            if (showResetPill)
              Positioned(
                top: 8,
                left: 0,
                right: 0,
                child: Center(
                  child: Material(
                    color: Colors.transparent,
                    child: InkWell(
                      borderRadius: BorderRadius.circular(14),
                      onTap: () {
                        _animateZoomTo(
                          targetScale: 1.0,
                          focalViewportPoint: _viewportSize.center(Offset.zero),
                        );
                        widget.onExternalZoomReset();
                      },
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: widget.theme.chromeBg.withValues(alpha: 0.94),
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: widget.theme.chromeBorder),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withValues(alpha: 0.12),
                              blurRadius: 6,
                            ),
                          ],
                        ),
                        child: Text(
                          'تكبير ${toArabicDigits((_scale * 100).round())}٪ · إعادة ١٠٠٪',
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w800,
                            color: widget.theme.chromeAccent,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}
