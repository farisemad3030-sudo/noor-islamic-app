import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_colors.dart';
import 'extras_models.dart';
import 'extras_providers.dart';

class TasbeehScreen extends ConsumerStatefulWidget {
  const TasbeehScreen({super.key});

  @override
  ConsumerState<TasbeehScreen> createState() => _TasbeehScreenState();
}

class _TasbeehScreenState extends ConsumerState<TasbeehScreen> {
  double _scale = 1.0;

  Future<void> _handleTap() async {
    final state = ref.read(tasbeehProvider);
    setState(() => _scale = 0.95);
    final completedRound = await ref.read(tasbeehProvider.notifier).increment();
    if (state.hapticEnabled) {
      if (completedRound) {
        await HapticFeedback.heavyImpact();
      } else {
        await HapticFeedback.lightImpact();
      }
    }
    if (state.soundEnabled) {
      await SystemSound.play(SystemSoundType.click);
    }
    if (mounted) {
      await Future<void>.delayed(const Duration(milliseconds: 70));
      if (mounted) setState(() => _scale = 1.0);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final state = ref.watch(tasbeehProvider);
    final notifier = ref.read(tasbeehProvider.notifier);
    final todayTotal = state.countForDay(DateTime.now());
    final progress = (state.count / state.target).clamp(0.0, 1.0);
    final reducedMotion = MediaQuery.disableAnimationsOf(context);

    return Scaffold(
      appBar: AppBar(
        title: const Text('السبحة الإلكترونية'),
        actions: [
          IconButton(
            tooltip: 'السجل اليومي',
            icon: const Icon(Icons.bar_chart_rounded),
            onPressed: () => _showHistorySheet(context, state),
          ),
          IconButton(
            tooltip: 'إضافة ذكر خاص',
            icon: const Icon(Icons.add_circle_outline_rounded),
            onPressed: () => _showAddPhraseDialog(context, notifier),
          ),
        ],
      ),
      body: Column(
        children: [
          // Phrase horizontal selector
          SizedBox(
            height: 52,
            child: ListView.separated(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
              scrollDirection: Axis.horizontal,
              itemCount: state.phrases.length,
              separatorBuilder: (_, _) => const SizedBox(width: 8),
              itemBuilder: (context, index) {
                final phrase = state.phrases[index];
                final selected = phrase.id == state.selectedPhraseId;
                return InputChip(
                  selected: selected,
                  label: Text(
                    phrase.text,
                    style: TextStyle(
                      fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
                      fontSize: 13,
                    ),
                  ),
                  onPressed: () => notifier.selectPhrase(phrase.id),
                  onDeleted: phrase.isCustom
                      ? () => notifier.deleteCustomPhrase(phrase.id)
                      : null,
                );
              },
            ),
          ),

          // Target selector chips (33 / 99 / 100 / Custom)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  'الهدف:',
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(width: 8),
                for (final t in const [33, 99, 100]) ...[
                  ChoiceChip(
                    label: Text(toArabicDigitsExtras(t)),
                    selected: state.target == t,
                    visualDensity: VisualDensity.compact,
                    onSelected: (_) => notifier.setTarget(t),
                  ),
                  const SizedBox(width: 6),
                ],
                ActionChip(
                  label: Text(
                    const [33, 99, 100].contains(state.target)
                        ? 'مخصص'
                        : toArabicDigitsExtras(state.target),
                  ),
                  visualDensity: VisualDensity.compact,
                  onPressed: () => _showCustomTargetDialog(
                    context,
                    notifier,
                    state.target,
                  ),
                ),
              ],
            ),
          ),

          const SizedBox(height: 8),

          // Active phrase display card
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Card(
              child: Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                child: Column(
                  children: [
                    Text(
                      state.activePhrase.text,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        fontFamily: 'Amiri',
                        fontSize: 24,
                        fontWeight: FontWeight.w700,
                        height: 1.5,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 14,
                      children: [
                        Text(
                          'الدورات المكتملة: ${toArabicDigitsExtras(state.rounds)}',
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w700,
                            color: theme.colorScheme.primary,
                          ),
                        ),
                        Text(
                          'تسبيح اليوم: ${toArabicDigitsExtras(todayTotal)}',
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w700,
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),

          // Giant circular tap counter with smooth progress ring & count transition
          Expanded(
            child: Center(
              child: GestureDetector(
                onTap: _handleTap,
                child: AnimatedScale(
                  scale: reducedMotion ? 1.0 : _scale,
                  duration: const Duration(milliseconds: 90),
                  curve: Curves.easeOutCubic,
                  child: SizedBox(
                    width: 246,
                    height: 246,
                    child: RepaintBoundary(
                      child: TweenAnimationBuilder<double>(
                        tween: Tween<double>(end: progress),
                        duration: reducedMotion
                            ? Duration.zero
                            : const Duration(milliseconds: 180),
                        curve: Curves.easeOutCubic,
                        builder: (context, animatedProgress, child) {
                          return CustomPaint(
                            painter: _TasbeehRingPainter(
                              progress: animatedProgress,
                              trackColor:
                                  theme.colorScheme.surfaceContainerHighest,
                              progressColor: AppColors.goldPrimary,
                            ),
                            child: child,
                          );
                        },
                        child: Center(
                          child: Container(
                            width: 206,
                            height: 206,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              gradient: const LinearGradient(
                                begin: Alignment.topRight,
                                end: Alignment.bottomLeft,
                                colors: [
                                  AppColors.emeraldMedium,
                                  AppColors.emeraldDeep,
                                ],
                              ),
                              boxShadow: [
                                BoxShadow(
                                  color: AppColors.emeraldPrimary
                                      .withValues(alpha: 0.35),
                                  blurRadius: 20,
                                  offset: const Offset(0, 8),
                                ),
                              ],
                              border: Border.all(
                                color: AppColors.goldPrimary
                                    .withValues(alpha: 0.7),
                                width: 2,
                              ),
                            ),
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                AnimatedSwitcher(
                                  duration: reducedMotion
                                      ? Duration.zero
                                      : const Duration(milliseconds: 140),
                                  switchInCurve: Curves.easeOutCubic,
                                  switchOutCurve: Curves.easeInCubic,
                                  transitionBuilder: (child, anim) =>
                                      FadeTransition(
                                    opacity: anim,
                                    child: ScaleTransition(
                                      scale: Tween<double>(
                                        begin: 0.92,
                                        end: 1.0,
                                      ).animate(anim),
                                      child: child,
                                    ),
                                  ),
                                  child: Text(
                                    toArabicDigitsExtras(state.count),
                                    key: ValueKey<int>(state.count),
                                    style: const TextStyle(
                                      fontSize: 56,
                                      fontWeight: FontWeight.w800,
                                      color: Colors.white,
                                      height: 1.1,
                                    ),
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  'من ${toArabicDigitsExtras(state.target)}',
                                  style: const TextStyle(
                                    fontSize: 14,
                                    fontWeight: FontWeight.w700,
                                    color: AppColors.goldBright,
                                  ),
                                ),
                                const SizedBox(height: 8),
                                const Text(
                                  'اضغط للتسبيح',
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: Colors.white70,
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
              ),
            ),
          ),

          // Bottom controls bar
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: [
                  _ControlButton(
                    icon: Icons.refresh_rounded,
                    label: 'تصفير',
                    active: false,
                    onTap: () => notifier.resetCurrent(),
                  ),
                  _ControlButton(
                    icon: state.hapticEnabled
                        ? Icons.vibration_rounded
                        : Icons.phone_android_rounded,
                    label: 'الاهتزاز',
                    active: state.hapticEnabled,
                    onTap: () => notifier.toggleHaptic(),
                  ),
                  _ControlButton(
                    icon: state.soundEnabled
                        ? Icons.volume_up_rounded
                        : Icons.volume_off_rounded,
                    label: 'الصوت',
                    active: state.soundEnabled,
                    onTap: () => notifier.toggleSound(),
                  ),
                  _ControlButton(
                    icon: Icons.history_rounded,
                    label: 'السجل',
                    active: false,
                    onTap: () => _showHistorySheet(context, state),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _showAddPhraseDialog(
    BuildContext context,
    TasbeehNotifier notifier,
  ) async {
    final res = await showDialog<(String, int)>(
      context: context,
      builder: (_) => const _AddPhraseDialog(),
    );
    if (res != null) {
      await notifier.addCustomPhrase(res.$1, res.$2);
    }
  }

  Future<void> _showCustomTargetDialog(
    BuildContext context,
    TasbeehNotifier notifier,
    int currentTarget,
  ) async {
    final res = await showDialog<int>(
      context: context,
      builder: (_) => _CustomTargetDialog(initialTarget: currentTarget),
    );
    if (res != null && res >= 1) {
      await notifier.setTarget(res);
    }
  }

  void _showHistorySheet(BuildContext context, TasbeehState state) {
    final theme = Theme.of(context);
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final last7 = List.generate(7, (i) {
      final day = today.subtract(Duration(days: i));
      return (day, state.countForDay(day));
    });
    final maxVal = last7.fold<int>(1, (acc, e) => math.max(acc, e.$2));
    final weekTotal = last7.fold<int>(0, (acc, e) => acc + e.$2);

    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => Padding(
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'سجل التسبيح اليومي',
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: _SummaryBox(
                    label: 'اليوم',
                    value: toArabicDigitsExtras(state.countForDay(today)),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _SummaryBox(
                    label: 'آخر ٧ أيام',
                    value: toArabicDigitsExtras(weekTotal),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _SummaryBox(
                    label: 'الإجمالي',
                    value: toArabicDigitsExtras(state.totalAllTime),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            for (final (day, count) in last7)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Row(
                  children: [
                    SizedBox(
                      width: 78,
                      child: Text(
                        _shortArabicDay(day, today),
                        style: const TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    Expanded(
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(6),
                        child: LinearProgressIndicator(
                          value: count == 0
                              ? 0.0
                              : (count / maxVal).clamp(0.05, 1.0),
                          minHeight: 10,
                          color: AppColors.goldPrimary,
                          backgroundColor:
                              theme.colorScheme.surfaceContainerHighest,
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    SizedBox(
                      width: 44,
                      child: Text(
                        toArabicDigitsExtras(count),
                        textAlign: TextAlign.end,
                        style: const TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }

  String _shortArabicDay(DateTime day, DateTime today) {
    if (day == today) return 'اليوم';
    if (day == today.subtract(const Duration(days: 1))) return 'أمس';
    return '${toArabicDigitsExtras(day.day)}/${toArabicDigitsExtras(day.month)}';
  }
}

class _AddPhraseDialog extends StatefulWidget {
  const _AddPhraseDialog();

  @override
  State<_AddPhraseDialog> createState() => _AddPhraseDialogState();
}

class _AddPhraseDialogState extends State<_AddPhraseDialog> {
  final _textCtrl = TextEditingController();
  final _targetCtrl = TextEditingController(text: '33');

  @override
  void dispose() {
    _textCtrl.dispose();
    _targetCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('إضافة ذكر للسبحة'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextField(
            controller: _textCtrl,
            decoration: const InputDecoration(
              labelText: 'نص الذكر',
              hintText: 'مثال: سبحان الله العظيم',
            ),
            autofocus: true,
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _targetCtrl,
            keyboardType: TextInputType.number,
            decoration: const InputDecoration(
              labelText: 'عدد الهدف الافتراضي',
            ),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('إلغاء'),
        ),
        FilledButton(
          onPressed: () {
            final text = _textCtrl.text.trim();
            final target = int.tryParse(_targetCtrl.text.trim()) ?? 33;
            if (text.isNotEmpty) {
              Navigator.of(context).pop((text, target));
            }
          },
          child: const Text('حفظ'),
        ),
      ],
    );
  }
}

class _CustomTargetDialog extends StatefulWidget {
  const _CustomTargetDialog({required this.initialTarget});

  final int initialTarget;

  @override
  State<_CustomTargetDialog> createState() => _CustomTargetDialogState();
}

class _CustomTargetDialogState extends State<_CustomTargetDialog> {
  late final TextEditingController _ctrl;

  @override
  void initState() {
    super.initState();
    _ctrl = TextEditingController(text: widget.initialTarget.toString());
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('تحديد هدف مخصص'),
      content: TextField(
        controller: _ctrl,
        keyboardType: TextInputType.number,
        autofocus: true,
        decoration: const InputDecoration(
          labelText: 'العدد المطلوب للدورة',
          hintText: 'مثال: 1000',
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('إلغاء'),
        ),
        FilledButton(
          onPressed: () {
            final parsed = int.tryParse(_ctrl.text.trim());
            if (parsed != null && parsed >= 1) {
              Navigator.of(context).pop(parsed);
            }
          },
          child: const Text('تطبيق'),
        ),
      ],
    );
  }
}

class _ControlButton extends StatelessWidget {
  const _ControlButton({
    required this.icon,
    required this.label,
    required this.active,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final bg = active
        ? theme.colorScheme.primaryContainer
        : theme.colorScheme.surfaceContainerHighest;
    final fg = active
        ? theme.colorScheme.onPrimaryContainer
        : theme.colorScheme.onSurfaceVariant;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: AnimatedContainer(
        duration: MediaQuery.disableAnimationsOf(context)
            ? Duration.zero
            : const Duration(milliseconds: 180),
        curve: Curves.easeOutCubic,
        width: 72,
        padding: const EdgeInsets.symmetric(vertical: 10),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(14),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 22, color: fg),
            const SizedBox(height: 4),
            Text(
              label,
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w700,
                color: fg,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SummaryBox extends StatelessWidget {
  const _SummaryBox({
    required this.label,
    required this.value,
  });

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 8),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        children: [
          Text(
            value,
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w800,
              color: theme.colorScheme.primary,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            label,
            style: TextStyle(
              fontSize: 11.5,
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}

class _TasbeehRingPainter extends CustomPainter {
  const _TasbeehRingPainter({
    required this.progress,
    required this.trackColor,
    required this.progressColor,
  });

  final double progress;
  final Color trackColor;
  final Color progressColor;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = size.width / 2 - 8;

    final trackPaint = Paint()
      ..color = trackColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = 9;
    canvas.drawCircle(center, radius, trackPaint);

    if (progress > 0) {
      final arcPaint = Paint()
        ..color = progressColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = 9
        ..strokeCap = StrokeCap.round;
      canvas.drawArc(
        Rect.fromCircle(center: center, radius: radius),
        -math.pi / 2,
        2 * math.pi * progress,
        false,
        arcPaint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _TasbeehRingPainter oldDelegate) {
    return oldDelegate.progress != progress ||
        oldDelegate.trackColor != trackColor ||
        oldDelegate.progressColor != progressColor;
  }
}
