import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/router.dart';
import '../../core/theme/app_colors.dart';
import '../prayer/prayer_models.dart';
import '../prayer/prayer_providers.dart';
import 'extras_models.dart';
import 'extras_providers.dart';

class RemindersSettingsScreen extends ConsumerWidget {
  const RemindersSettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final settings = ref.watch(azkarRemindersProvider);
    final notifier = ref.read(azkarRemindersProvider.notifier);
    final prayerSettings = ref.watch(prayerSettingsProvider);
    final prayerService = ref.watch(prayerTimesServiceProvider);
    final todaySchedule = prayerService.computeDay(DateTime.now(), prayerSettings);

    final morningPreview = todaySchedule
        .timeFor(FardPrayer.fajr)
        .add(Duration(minutes: settings.morningAfterFajrMin));
    final eveningPreview = todaySchedule
        .timeFor(FardPrayer.asr)
        .add(Duration(minutes: settings.eveningAfterAsrMin));

    return Scaffold(
      appBar: AppBar(
        title: const Text('تذكيرات الأذكار والصلاة على النبي ﷺ'),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 10, 16, 28),
        children: [
          // Morning Azkar
          Card(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 10, 14, 14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    secondary: const Icon(
                      Icons.wb_sunny_rounded,
                      color: AppColors.goldPrimary,
                    ),
                    title: const Text(
                      'تذكير أذكار الصباح',
                      style: TextStyle(fontWeight: FontWeight.w800),
                    ),
                    subtitle: Text(
                      'بعد الفجر بـ ${toArabicDigitsExtras(settings.morningAfterFajrMin)} دقيقة (اليوم ${_formatTime(morningPreview)})',
                    ),
                    value: settings.morningEnabled,
                    onChanged: (v) =>
                        notifier.update(settings.copyWith(morningEnabled: v)),
                  ),
                  if (settings.morningEnabled) ...[
                    const SizedBox(height: 4),
                    Wrap(
                      spacing: 8,
                      children: [
                        for (final mins in const [5, 15, 20, 30, 45, 60])
                          ChoiceChip(
                            label: Text('${toArabicDigitsExtras(mins)} د'),
                            selected: settings.morningAfterFajrMin == mins,
                            visualDensity: VisualDensity.compact,
                            onSelected: (_) => notifier.update(
                              settings.copyWith(morningAfterFajrMin: mins),
                            ),
                          ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
          ),

          const SizedBox(height: 12),

          // Evening Azkar
          Card(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 10, 14, 14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    secondary: const Icon(
                      Icons.wb_twilight_rounded,
                      color: AppColors.goldPrimary,
                    ),
                    title: const Text(
                      'تذكير أذكار المساء',
                      style: TextStyle(fontWeight: FontWeight.w800),
                    ),
                    subtitle: Text(
                      'بعد العصر بـ ${toArabicDigitsExtras(settings.eveningAfterAsrMin)} دقيقة (اليوم ${_formatTime(eveningPreview)})',
                    ),
                    value: settings.eveningEnabled,
                    onChanged: (v) =>
                        notifier.update(settings.copyWith(eveningEnabled: v)),
                  ),
                  if (settings.eveningEnabled) ...[
                    const SizedBox(height: 4),
                    Wrap(
                      spacing: 8,
                      children: [
                        for (final mins in const [5, 15, 20, 30, 45, 60])
                          ChoiceChip(
                            label: Text('${toArabicDigitsExtras(mins)} د'),
                            selected: settings.eveningAfterAsrMin == mins,
                            visualDensity: VisualDensity.compact,
                            onSelected: (_) => notifier.update(
                              settings.copyWith(eveningAfterAsrMin: mins),
                            ),
                          ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
          ),

          const SizedBox(height: 12),

          // Sleep Azkar
          Card(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
              child: Column(
                children: [
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    secondary: const Icon(
                      Icons.bedtime_rounded,
                      color: AppColors.goldPrimary,
                    ),
                    title: const Text(
                      'تذكير أذكار النوم',
                      style: TextStyle(fontWeight: FontWeight.w800),
                    ),
                    subtitle: Text(
                      'يومياً الساعة ${_formatHourMin(settings.sleepHour, settings.sleepMinute)}',
                    ),
                    value: settings.sleepEnabled,
                    onChanged: (v) =>
                        notifier.update(settings.copyWith(sleepEnabled: v)),
                  ),
                  if (settings.sleepEnabled)
                    Align(
                      alignment: AlignmentDirectional.centerStart,
                      child: OutlinedButton.icon(
                        onPressed: () async {
                          final picked = await showTimePicker(
                            context: context,
                            initialTime: TimeOfDay(
                              hour: settings.sleepHour,
                              minute: settings.sleepMinute,
                            ),
                          );
                          if (picked != null) {
                            await notifier.update(
                              settings.copyWith(
                                sleepHour: picked.hour,
                                sleepMinute: picked.minute,
                              ),
                            );
                          }
                        },
                        icon: const Icon(Icons.access_time_rounded, size: 18),
                        label: Text(
                          'تغيير الوقت (${_formatHourMin(settings.sleepHour, settings.sleepMinute)})',
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),

          const SizedBox(height: 12),

          // Salawat on the Prophet ﷺ
          Card(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 10, 14, 14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    secondary: const Icon(
                      Icons.auto_awesome_rounded,
                      color: AppColors.goldPrimary,
                    ),
                    title: const Text(
                      'تذكير «صلّ على النبي ﷺ»',
                      style: TextStyle(fontWeight: FontWeight.w800),
                    ),
                    subtitle: Text(
                      'كل ${_intervalLabel(settings.salawatIntervalHours)} · من ${_formatHour(settings.salawatStartHour)} إلى ${_formatHour(settings.salawatEndHour)}',
                    ),
                    value: settings.salawatEnabled,
                    onChanged: (v) =>
                        notifier.update(settings.copyWith(salawatEnabled: v)),
                  ),
                  if (settings.salawatEnabled) ...[
                    const SizedBox(height: 6),
                    Text(
                      'معدل التكرار:',
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 8,
                      children: [
                        for (final hours in const [1, 2, 3, 4, 6])
                          ChoiceChip(
                            label: Text('كل ${_intervalLabel(hours)}'),
                            selected: settings.salawatIntervalHours == hours,
                            visualDensity: VisualDensity.compact,
                            onSelected: (_) => notifier.update(
                              settings.copyWith(salawatIntervalHours: hours),
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: _HourDropdown(
                            label: 'بداية التذكير',
                            value: settings.salawatStartHour,
                            hours: const [5, 6, 7, 8, 9, 10, 11, 12],
                            onChanged: (h) {
                              if (h != null && h < settings.salawatEndHour) {
                                notifier.update(
                                  settings.copyWith(salawatStartHour: h),
                                );
                              }
                            },
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: _HourDropdown(
                            label: 'نهاية التذكير (الهدوء)',
                            value: settings.salawatEndHour,
                            hours: const [18, 19, 20, 21, 22, 23],
                            onChanged: (h) {
                              if (h != null && h > settings.salawatStartHour) {
                                notifier.update(
                                  settings.copyWith(salawatEndHour: h),
                                );
                              }
                            },
                          ),
                        ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
          ),

          const SizedBox(height: 16),

          // Instant test notification & diagnostics link
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  FilledButton.icon(
                    onPressed: () async {
                      final ok = await ref
                          .read(remindersBridgeProvider)
                          .sendTest(
                            title: 'صلّ على النبي ﷺ',
                            body:
                                'اللَّهُمَّ صَلِّ وَسَلِّمْ وَبَارِكْ عَلَى نَبِيِّنَا مُحَمَّدٍ — إشعار تجريبي ناجح ✓',
                          );
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text(
                              ok
                                  ? 'تم إرسال إشعار التذكير التجريبي الآن'
                                  : 'تعذّر إرسال الإشعار — تأكد من تفعيل إذن الإشعارات',
                            ),
                          ),
                        );
                      }
                    },
                    icon: const Icon(Icons.notifications_active_rounded),
                    label: const Text('اختبار إشعار التذكير الآن'),
                  ),
                  const SizedBox(height: 8),
                  OutlinedButton.icon(
                    onPressed: () => context.push(AppRoutes.reminderCheck),
                    icon: const Icon(Icons.health_and_safety_outlined),
                    label: const Text('فحص أذونات التنبيهات والبطارية'),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  String _intervalLabel(int hours) {
    if (hours == 1) return 'ساعة';
    if (hours == 2) return 'ساعتين';
    return '${toArabicDigitsExtras(hours)} ساعات';
  }

  String _formatTime(DateTime dt) => _formatHourMin(dt.hour, dt.minute);

  String _formatHourMin(int hour, int minute) {
    final h12 = hour % 12 == 0 ? 12 : hour % 12;
    final period = hour < 12 ? 'ص' : 'م';
    final min = minute.toString().padLeft(2, '0');
    return '${toArabicDigitsExtras(h12)}:${toArabicDigitsExtras(min)} $period';
  }

  String _formatHour(int hour) {
    final h12 = hour % 12 == 0 ? 12 : hour % 12;
    final period = hour < 12 ? 'ص' : 'م';
    return '${toArabicDigitsExtras(h12)} $period';
  }
}

class _HourDropdown extends StatelessWidget {
  const _HourDropdown({
    required this.label,
    required this.value,
    required this.hours,
    required this.onChanged,
  });

  final String label;
  final int value;
  final List<int> hours;
  final ValueChanged<int?> onChanged;

  @override
  Widget build(BuildContext context) {
    final effectiveHours =
        (hours.contains(value) ? [...hours] : [...hours, value])..sort();
    return InputDecorator(
      decoration: InputDecoration(
        labelText: label,
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<int>(
          value: value,
          isExpanded: true,
          items: [
            for (final h in effectiveHours)
              DropdownMenuItem(
                value: h,
                child: Text(_hourText(h)),
              ),
          ],
          onChanged: onChanged,
        ),
      ),
    );
  }

  String _hourText(int hour) {
    final h12 = hour % 12 == 0 ? 12 : hour % 12;
    final period = hour < 12 ? 'صباحاً' : 'مساءً';
    return '${toArabicDigitsExtras(h12)}:٠٠ $period';
  }
}
