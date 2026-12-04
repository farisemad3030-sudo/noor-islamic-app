import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:flutter_compass/flutter_compass.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sensors_plus/sensors_plus.dart';

import '../../core/platform/noor_actions_client.dart';
import '../../core/theme/app_colors.dart';
import '../prayer/prayer_providers.dart';
import 'extras_models.dart';

class _CompassTelemetry {
  const _CompassTelemetry({
    this.heading,
    this.accuracy,
    this.compassUnavailable = false,
    this.isFlat = true,
    this.tiltDegrees = 0,
  });

  final double? heading;
  final double? accuracy;
  final bool compassUnavailable;
  final bool isFlat;
  final double tiltDegrees;

  _CompassTelemetry copyWith({
    double? heading,
    double? accuracy,
    bool? compassUnavailable,
    bool? isFlat,
    double? tiltDegrees,
  }) {
    return _CompassTelemetry(
      heading: heading ?? this.heading,
      accuracy: accuracy ?? this.accuracy,
      compassUnavailable: compassUnavailable ?? this.compassUnavailable,
      isFlat: isFlat ?? this.isFlat,
      tiltDegrees: tiltDegrees ?? this.tiltDegrees,
    );
  }
}

class QiblaScreen extends ConsumerStatefulWidget {
  const QiblaScreen({super.key});

  @override
  ConsumerState<QiblaScreen> createState() => _QiblaScreenState();
}

class _QiblaScreenState extends ConsumerState<QiblaScreen> {
  final ValueNotifier<_CompassTelemetry> _telemetry =
      ValueNotifier(const _CompassTelemetry());

  StreamSubscription<CompassEvent>? _compassSub;
  StreamSubscription<AccelerometerEvent>? _accelSub;

  double? _smoothedHeading;
  bool _wasAligned = false;
  double _declinationDegrees = 0.0;
  double _currentQiblaBearing = 0.0;
  (double, double)? _lastDeclinationCoords;

  @override
  void initState() {
    super.initState();
    _initSensors();
  }

  void _syncDeclinationIfNeeded(double lat, double lng) {
    final coords = (lat, lng);
    if (_lastDeclinationCoords == coords) return;
    _lastDeclinationCoords = coords;
    unawaited(() async {
      final decl = await const NoorActionsClient().getMagneticDeclination(
        latitude: lat,
        longitude: lng,
      );
      if (!mounted) return;
      _declinationDegrees = decl;
    }());
  }

  /// Shortest-path low-pass angular filter so crossing 0°/360° never spins backward.
  double _smoothHeading(double raw) {
    final normalized = ((raw % 360.0) + 360.0) % 360.0;
    final prev = _smoothedHeading;
    if (prev == null) {
      _smoothedHeading = normalized;
      return normalized;
    }
    var delta = (normalized - prev) % 360.0;
    if (delta > 180.0) delta -= 360.0;
    if (delta < -180.0) delta += 360.0;
    if (delta.abs() < 0.5) return prev;
    final next = ((prev + delta * 0.28) % 360.0 + 360.0) % 360.0;
    _smoothedHeading = next;
    return next;
  }

  void _initSensors() {
    try {
      final stream = FlutterCompass.events;
      if (stream == null) {
        _telemetry.value = _telemetry.value.copyWith(compassUnavailable: true);
      } else {
        _compassSub = stream.listen(
          (event) {
            final raw = event.heading;
            if (raw == null) {
              if (!_telemetry.value.compassUnavailable) {
                _telemetry.value =
                    _telemetry.value.copyWith(compassUnavailable: true);
              }
              return;
            }
            final prev = _telemetry.value;
            final trueHeading = QiblaMath.magneticToTrueHeading(
              raw,
              _declinationDegrees,
            );
            final nextHeading = _smoothHeading(trueHeading);
            final aligned = QiblaMath.isAligned(
              qiblaBearing: _currentQiblaBearing,
              heading: nextHeading,
            );
            if (aligned && !_wasAligned) {
              HapticFeedback.mediumImpact();
            }
            _wasAligned = aligned;

            if (prev.heading == nextHeading &&
                prev.accuracy == event.accuracy &&
                !prev.compassUnavailable) {
              return;
            }
            _telemetry.value = prev.copyWith(
              heading: nextHeading,
              accuracy: event.accuracy,
              compassUnavailable: false,
            );
          },
          onError: (_) {
            _telemetry.value =
                _telemetry.value.copyWith(compassUnavailable: true);
          },
        );
      }
    } catch (_) {
      _telemetry.value = _telemetry.value.copyWith(compassUnavailable: true);
    }

    try {
      _accelSub = accelerometerEventStream().listen(
        (event) {
          final tilt = QiblaMath.tiltDegreesFromAccelerometer(
            event.x,
            event.y,
            event.z,
          );
          final flat = tilt <= 22.0;
          final prev = _telemetry.value;
          if ((tilt - prev.tiltDegrees).abs() >= 2.5 || flat != prev.isFlat) {
            _telemetry.value = prev.copyWith(
              tiltDegrees: tilt,
              isFlat: flat,
            );
          }
        },
        onError: (_) {},
      );
    } catch (_) {
      // Sensor unavailable (e.g. headless test or desktop)
    }
  }

  @override
  void dispose() {
    _compassSub?.cancel();
    _accelSub?.cancel();
    _telemetry.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final settings = ref.watch(prayerSettingsProvider);
    final prayerService = ref.watch(prayerTimesServiceProvider);

    final qiblaBearing = prayerService.qiblaBearing(
      settings.latitude,
      settings.longitude,
    );
    _currentQiblaBearing = qiblaBearing;
    _syncDeclinationIfNeeded(settings.latitude, settings.longitude);
    final distanceKm = QiblaMath.distanceToMakkahKm(
      settings.latitude,
      settings.longitude,
    );
    final cardinal = QiblaMath.cardinalDirectionAr(qiblaBearing);
    final reducedMotion = MediaQuery.disableAnimationsOf(context);

    return Scaffold(
      appBar: AppBar(
        title: const Text('اتجاه القبلة'),
        actions: [
          IconButton(
            tooltip: 'معايرة البوصلة',
            icon: const Icon(Icons.screen_rotation_rounded),
            onPressed: () => _showCalibrationDialog(context),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
        children: [
          // Static Location & Qibla header card (never rebuilds at 60Hz)
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Row(
                children: [
                  Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      color: theme.colorScheme.primaryContainer,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Icon(
                      Icons.location_on_rounded,
                      color: theme.colorScheme.onPrimaryContainer,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '${settings.cityName}، ${settings.countryName}',
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          'زاوية القبلة: ${toArabicDigitsExtras(qiblaBearing.round())}° ($cardinal)',
                          style: TextStyle(
                            fontSize: 12.5,
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                    decoration: BoxDecoration(
                      color: theme.colorScheme.secondaryContainer,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(
                      '${toArabicDigitsExtras(distanceKm.round())} كم',
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w800,
                        color: theme.colorScheme.onSecondaryContainer,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),

          const SizedBox(height: 12),

          // Isolated high-frequency telemetry region (chips + compass dial)
          ValueListenableBuilder<_CompassTelemetry>(
            valueListenable: _telemetry,
            builder: (context, t, _) {
              final heading = t.heading;
              final hasLiveHeading = heading != null && !t.compassUnavailable;
              final aligned = hasLiveHeading &&
                  QiblaMath.isAligned(
                    qiblaBearing: qiblaBearing,
                    heading: heading,
                  );

              final relativeAngle = hasLiveHeading
                  ? QiblaMath.relativeQiblaAngle(
                      qiblaBearing: qiblaBearing,
                      heading: heading,
                    )
                  : qiblaBearing;

              return Column(
                children: [
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    alignment: WrapAlignment.center,
                    children: [
                      _StatusChip(
                        icon: t.isFlat
                            ? Icons.check_circle_rounded
                            : Icons.screen_lock_rotation_rounded,
                        label: t.isFlat
                            ? 'الهاتف مستوٍ'
                            : 'اجعل الهاتف أفقياً (${toArabicDigitsExtras(t.tiltDegrees.round())}°)',
                        color: t.isFlat ? AppColors.success : AppColors.warning,
                      ),
                      if (hasLiveHeading)
                        _StatusChip(
                          icon: aligned
                              ? Icons.mosque_rounded
                              : Icons.compass_calibration_rounded,
                          label: aligned
                              ? 'أنت الآن باتجاه القبلة ✓'
                              : _directionGuidance(relativeAngle),
                          color: aligned
                              ? AppColors.success
                              : theme.colorScheme.primary,
                        )
                      else
                        const _StatusChip(
                          icon: Icons.info_outline_rounded,
                          label: 'عرض الزاوية الثابتة (المستشعر غير نشط)',
                          color: AppColors.warning,
                        ),
                      if (t.accuracy != null)
                        _StatusChip(
                          icon: Icons.speed_rounded,
                          label: _accuracyLabel(t.accuracy!),
                          color: QiblaMath.classifyAccuracy(t.accuracy) ==
                                  QiblaAccuracyLevel.high
                              ? AppColors.success
                              : AppColors.warning,
                        ),
                    ],
                  ),
                  const SizedBox(height: 18),
                  Center(
                    child: RepaintBoundary(
                      child: AnimatedContainer(
                        duration: reducedMotion
                            ? Duration.zero
                            : const Duration(milliseconds: 200),
                        curve: Curves.easeOutCubic,
                        width: 300,
                        height: 300,
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          gradient: RadialGradient(
                            colors: aligned
                                ? [
                                    AppColors.success.withValues(alpha: 0.18),
                                    theme.colorScheme.surface,
                                  ]
                                : [
                                    theme.colorScheme.primary
                                        .withValues(alpha: 0.08),
                                    theme.colorScheme.surface,
                                  ],
                          ),
                          border: Border.all(
                            color: aligned
                                ? AppColors.success
                                : AppColors.goldPrimary.withValues(alpha: 0.7),
                            width: aligned ? 3.0 : 2.0,
                          ),
                        ),
                        child: CustomPaint(
                          painter: _QiblaCompassPainter(
                            headingDegrees: hasLiveHeading ? heading : 0,
                            qiblaBearingDegrees: qiblaBearing,
                            isAligned: aligned,
                            isDark: theme.brightness == Brightness.dark,
                            primaryColor: theme.colorScheme.primary,
                            textColor: theme.colorScheme.onSurface,
                          ),
                          child: Center(
                            child: AnimatedContainer(
                              duration: reducedMotion
                                  ? Duration.zero
                                  : const Duration(milliseconds: 200),
                              curve: Curves.easeOutCubic,
                              width: 66,
                              height: 66,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: aligned
                                    ? AppColors.success
                                    : AppColors.emeraldPrimary,
                                border: Border.all(
                                  color: AppColors.goldBright,
                                  width: 2,
                                ),
                              ),
                              child: Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  const Icon(
                                    Icons.mosque_rounded,
                                    color: AppColors.goldBright,
                                    size: 22,
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    '${toArabicDigitsExtras(qiblaBearing.round())}°',
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 12,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 18),
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(14),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              const Icon(
                                Icons.straighten_rounded,
                                size: 20,
                                color: AppColors.goldPrimary,
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  'المسافة إلى الكعبة المشرفة: ${toArabicDigitsExtras(distanceKm.round())} كيلومتر',
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w700,
                                    fontSize: 13.5,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          Text(
                            hasLiveHeading
                                ? 'اتجاه الهاتف الحالي: ${toArabicDigitsExtras(((heading % 360) + 360).round() % 360)}° · وجّه السهم الذهبي نحو الأعلى حتى يتحول الإطار إلى الأخضر.'
                                : 'لم يرسل مستشعر البوصلة قراءة على هذا الجهاز. اتجاه القبلة من ${settings.cityName} هو ${toArabicDigitsExtras(qiblaBearing.round())}° نحو $cardinal (الشمال = ٠°).',
                            style: TextStyle(
                              fontSize: 12.5,
                              height: 1.5,
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                          const SizedBox(height: 12),
                          SizedBox(
                            width: double.infinity,
                            child: OutlinedButton.icon(
                              onPressed: () => _showCalibrationDialog(context),
                              icon: const Icon(Icons.gesture_rounded),
                              label: const Text(
                                'كيفية معايرة البوصلة (حركة رقم ٨)',
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              );
            },
          ),
        ],
      ),
    );
  }

  String _directionGuidance(double relativeAngle) {
    final absDeg = relativeAngle.abs().round();
    if (relativeAngle > 0) {
      return 'در لليمين ${toArabicDigitsExtras(absDeg)}°';
    }
    return 'در لليسار ${toArabicDigitsExtras(absDeg)}°';
  }

  String _accuracyLabel(double accuracy) {
    return switch (QiblaMath.classifyAccuracy(accuracy)) {
      QiblaAccuracyLevel.high => 'دقة البوصلة: جيدة',
      QiblaAccuracyLevel.medium => 'دقة البوصلة: متوسطة',
      QiblaAccuracyLevel.low => 'الدقة منخفضة — يُنصح بالمعايرة',
    };
  }

  void _showCalibrationDialog(BuildContext context) {
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Row(
          children: [
            Icon(Icons.compass_calibration_rounded, color: AppColors.goldPrimary),
            SizedBox(width: 8),
            Expanded(child: Text('معايرة البوصلة المغناطيسية')),
          ],
        ),
        content: const Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'للحصول على أدق اتجاه للقبلة:',
              style: TextStyle(fontWeight: FontWeight.w800),
            ),
            SizedBox(height: 8),
            Text('١. ابتعد عن الأجسام المعدنية والمغناطيس وأغطية الهاتف المغناطيسية.'),
            SizedBox(height: 6),
            Text('٢. حرّك الهاتف في الهواء على شكل رقم (8) باللغة الإنجليزية ٣ مرات متتالية.'),
            SizedBox(height: 6),
            Text('٣. ضع الهاتف مستوياً على راحة يدك ثم استدر حتى ينطبق السهم الذهبي على الأعلى.'),
          ],
        ),
        actions: [
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('حسناً'),
          ),
        ],
      ),
    );
  }
}

class _StatusChip extends StatelessWidget {
  const _StatusChip({
    required this.icon,
    required this.label,
    required this.color,
  });

  final IconData icon;
  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: color.withValues(alpha: 0.45)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 16, color: color),
          const SizedBox(width: 6),
          Text(
            label,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: color,
            ),
          ),
        ],
      ),
    );
  }
}

class _QiblaCompassPainter extends CustomPainter {
  const _QiblaCompassPainter({
    required this.headingDegrees,
    required this.qiblaBearingDegrees,
    required this.isAligned,
    required this.isDark,
    required this.primaryColor,
    required this.textColor,
  });

  final double headingDegrees;
  final double qiblaBearingDegrees;
  final bool isAligned;
  final bool isDark;
  final Color primaryColor;
  final Color textColor;

  static final Map<int, List<(double, TextPainter)>> _cardinalPainterCache = {};

  static List<(double, TextPainter)> _getCardinalPainters(Color textColor) {
    return _cardinalPainterCache.putIfAbsent(textColor.toARGB32(), () {
      final cardinals = [
        (0.0, 'ش', AppColors.danger),
        (90.0, 'ق', textColor),
        (180.0, 'ج', textColor),
        (270.0, 'غ', textColor),
      ];
      return cardinals
          .map(
            (item) => (
              item.$1,
              TextPainter(
                text: TextSpan(
                  text: item.$2,
                  style: TextStyle(
                    color: item.$3,
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                textDirection: TextDirection.rtl,
              )..layout(),
            ),
          )
          .toList(growable: false);
    });
  }

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = math.min(size.width, size.height) / 2 - 8;

    // Fixed top alignment notch (represents top of phone)
    final topMarkerPaint = Paint()
      ..color = isAligned ? AppColors.success : AppColors.goldPrimary
      ..style = PaintingStyle.fill;
    final topTriangle = Path()
      ..moveTo(center.dx, 2)
      ..lineTo(center.dx - 7, 13)
      ..lineTo(center.dx + 7, 13)
      ..close();
    canvas.drawPath(topTriangle, topMarkerPaint);

    // Rotate compass rose counter-clockwise by device heading
    canvas.save();
    canvas.translate(center.dx, center.dy);
    canvas.rotate(-headingDegrees * math.pi / 180.0);

    final ringPaint = Paint()
      ..color = (isDark ? AppColors.darkBorder : AppColors.lightBorder)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5;
    canvas.drawCircle(Offset.zero, radius, ringPaint);

    // Degree tick marks every 15 degrees
    for (var deg = 0; deg < 360; deg += 15) {
      final isMajor = deg % 90 == 0;
      final rad = (deg - 90) * math.pi / 180.0;
      final outer = Offset(math.cos(rad) * radius, math.sin(rad) * radius);
      final innerLen = isMajor ? radius - 14 : radius - 7;
      final inner = Offset(math.cos(rad) * innerLen, math.sin(rad) * innerLen);
      final tickPaint = Paint()
        ..color = deg == 0
            ? AppColors.danger
            : (isMajor
                ? AppColors.goldPrimary
                : textColor.withValues(alpha: 0.35))
        ..strokeWidth = isMajor ? 2.4 : 1.2;
      canvas.drawLine(inner, outer, tickPaint);
    }

    // Arabic Cardinal labels (N/E/S/W) using pre-laid-out cached TextPainters
    for (final (deg, tp) in _getCardinalPainters(textColor)) {
      final rad = (deg - 90) * math.pi / 180.0;
      final pos = Offset(
        math.cos(rad) * (radius - 28),
        math.sin(rad) * (radius - 28),
      );
      tp.paint(canvas, pos - Offset(tp.width / 2, tp.height / 2));
    }

    // Qibla needle rotated to qiblaBearingDegrees from North
    canvas.save();
    canvas.rotate(qiblaBearingDegrees * math.pi / 180.0);

    final needleColor = isAligned ? AppColors.success : AppColors.goldPrimary;
    final needlePaint = Paint()
      ..color = needleColor
      ..style = PaintingStyle.fill;

    final needlePath = Path()
      ..moveTo(0, -(radius - 16))
      ..lineTo(-10, -28)
      ..lineTo(0, -38)
      ..lineTo(10, -28)
      ..close();
    canvas.drawPath(needlePath, needlePaint);

    // Shaft from center to needle head
    final shaftPaint = Paint()
      ..color = needleColor
      ..strokeWidth = 3.2
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(const Offset(0, -34), Offset(0, -(radius - 26)), shaftPaint);

    // Subtle tail
    final tailPaint = Paint()
      ..color = primaryColor.withValues(alpha: 0.45)
      ..strokeWidth = 2.5
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(const Offset(0, 34), Offset(0, radius * 0.48), tailPaint);

    canvas.restore();
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _QiblaCompassPainter oldDelegate) {
    return oldDelegate.headingDegrees != headingDegrees ||
        oldDelegate.qiblaBearingDegrees != qiblaBearingDegrees ||
        oldDelegate.isAligned != isAligned ||
        oldDelegate.isDark != isDark;
  }
}
