import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_colors.dart';
import 'prayer_models.dart';
import 'prayer_providers.dart';

/// 6-Point "Prayer Reminder Check" diagnostic screen with Fix actions,
/// brand-specific battery instructions, and 1-tap Test Adhan / Iqama triggers.
class ReminderCheckScreen extends ConsumerWidget {
  const ReminderCheckScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final statusAsync = ref.watch(reminderStatusProvider);
    final settings = ref.watch(prayerSettingsProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('فحص التنبيهات'),
        actions: [
          IconButton(
            tooltip: 'إعادة الفحص',
            onPressed: () {
              ref.read(prayerSettingsProvider.notifier).resyncAlarmsNow();
              ref.read(reminderStatusProvider.notifier).refreshStatus();
            },
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
      ),
      body: statusAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (err, _) => Center(child: Text('تعذّر الفحص: $err')),
        data: (status) => ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
          children: [
            _StatusSummaryBanner(status: status),
            const SizedBox(height: 16),
            _CheckItemCard(
              number: '١',
              title: 'تحديد الموقع الجغرافي',
              subtitle:
                  'الموقع الحالي: ${settings.cityName}، ${settings.countryName}',
              passed: status.locationSet,
              actionLabel: 'تغيير',
              onAction: () => Navigator.of(context).pop(),
            ),
            const SizedBox(height: 10),
            _CheckItemCard(
              number: '٢',
              title: 'السماح بالإشعارات',
              subtitle: status.notificationsAllowed
                  ? 'الإشعارات مفعّلة لعرض تنبيهات الصلاة والعد التنازلي'
                  : 'الإشعارات معطّلة — لن يظهر إشعار الأذان أو الإقامة',
              passed: status.notificationsAllowed,
              actionLabel: 'إصلاح',
              onAction: () => ref
                  .read(reminderStatusProvider.notifier)
                  .fixItem('notifications'),
            ),
            const SizedBox(height: 10),
            _CheckItemCard(
              number: '٣',
              title: 'المنبّهات الدقيقة (Exact Alarms)',
              subtitle: status.exactAlarmsAllowed
                  ? 'مفعّلة — ينطلق الأذان والإقامة في الدقيقة المحددة تماماً'
                  : 'غير مفعّلة — قد يؤخّر النظام وقت الأذان في وضع السكون',
              passed: status.exactAlarmsAllowed,
              actionLabel: 'إصلاح',
              onAction: () => ref
                  .read(reminderStatusProvider.notifier)
                  .fixItem('exact_alarm'),
            ),
            const SizedBox(height: 10),
            _CheckItemCard(
              number: '٤',
              title: 'الظهور فوق شاشة القفل (Full-Screen)',
              subtitle: status.fullScreenIntentAllowed
                  ? 'مسموح — تظهر شاشة الأذان تلقائياً عندما يكون الهاتف مقفلاً'
                  : 'غير مسموح — سيعمل صوت الأذان كاملاً من الإشعار فقط',
              passed: status.fullScreenIntentAllowed,
              actionLabel: 'إصلاح',
              onAction: () => ref
                  .read(reminderStatusProvider.notifier)
                  .fixItem('full_screen_intent'),
            ),
            const SizedBox(height: 10),
            _CheckItemCard(
              number: '٥',
              title: 'استثناء توفير البطارية',
              subtitle: status.batteryOptimizationDisabled
                  ? 'التطبيق مستثنى من قيود البطارية في الخلفية'
                  : 'مهم جداً على هواتف شاومي وسامسونج وأوبو وريلمي لضمان عدم إيقاف الأذان',
              passed: status.batteryOptimizationDisabled,
              actionLabel: 'استثناء',
              onAction: () => ref
                  .read(reminderStatusProvider.notifier)
                  .fixItem('battery_optimization'),
            ),
            const SizedBox(height: 10),
            _CheckItemCard(
              number: '٦',
              title: 'مستوى صوت المنبّه وعدم الإزعاج',
              subtitle: status.alarmVolumeOk
                  ? 'مستوى صوت المنبّه (${status.alarmVolumePercent}%) جاهز للتشغيل'
                  : 'صوت المنبّه مكتوم (0%) أو محجوب بوضع عدم الإزعاج الكامل',
              passed: status.alarmVolumeOk,
              actionLabel: 'الصوت',
              onAction: () => ref
                  .read(reminderStatusProvider.notifier)
                  .fixItem('sound'),
            ),
            const SizedBox(height: 10),
            _CheckItemCard(
              number: '٧',
              title: 'التشغيل التلقائي في الخلفية (Auto-Start)',
              subtitle:
                  'مهم على هواتف شاومي (MIUI) وريلمي وأوبو وهواوي حتى لا يغلق النظام تنبيهات الأذان والودجت عند إغلاق التطبيق من القائمة.',
              passed: status.batteryOptimizationDisabled,
              actionLabel: 'فتح الإعداد',
              onAction: () =>
                  ref.read(adhanBridgeProvider).openSettings('autostart'),
            ),
            const SizedBox(height: 18),
            _BrandGuideCard(manufacturer: status.manufacturer),
            const SizedBox(height: 18),
            Text(
              'اختبار الأذان والإقامة المباشر',
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 8),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      'يمكنك تجربة تشغيل الأذان الكامل أو تنبيه الإقامة فوراً، أو جدولته بعد ١٠ ثوانٍ ثم قفل الشاشة للتأكد من ظهوره فوق شاشة القفل.',
                      style: TextStyle(
                        fontSize: 13,
                        height: 1.45,
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: FilledButton.icon(
                            onPressed: () {
                              ref.read(adhanBridgeProvider).triggerTestAlarm(
                                    type: AlarmEventType.adhan,
                                    prayer: FardPrayer.asr,
                                    delaySeconds: 0,
                                  );
                            },
                            icon: const Icon(Icons.volume_up_rounded),
                            label: const Text('تجربة الأذان الآن'),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: FilledButton.tonalIcon(
                            onPressed: () {
                              ref.read(adhanBridgeProvider).triggerTestAlarm(
                                    type: AlarmEventType.iqama,
                                    prayer: FardPrayer.asr,
                                    delaySeconds: 0,
                                  );
                            },
                            icon: const Icon(Icons.notifications_active_rounded),
                            label: const Text('تجربة الإقامة الآن'),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: () {
                              ref.read(adhanBridgeProvider).triggerTestAlarm(
                                    type: AlarmEventType.adhan,
                                    prayer: FardPrayer.fajr,
                                    delaySeconds: 10,
                                  );
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(
                                  content: Text(
                                    'سيعمل الأذان بعد ١٠ ثوانٍ — اقفل شاشة الهاتف الآن للتجربة!',
                                  ),
                                  behavior: SnackBarBehavior.floating,
                                ),
                              );
                            },
                            icon: const Icon(Icons.lock_clock_rounded),
                            label: const Text('أذان بعد ١٠ ثوانٍ (اقفل الشاشة)'),
                          ),
                        ),
                        const SizedBox(width: 8),
                        IconButton.filledTonal(
                          tooltip: 'إيقاف الصوت الحالي',
                          onPressed: () {
                            ref.read(adhanBridgeProvider).stopPlayback();
                          },
                          icon: const Icon(Icons.stop_rounded),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _StatusSummaryBanner extends StatelessWidget {
  const _StatusSummaryBanner({required this.status});

  final ReminderDiagnosticStatus status;

  @override
  Widget build(BuildContext context) {
    final healthy = status.allHealthy;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: healthy ? AppColors.emeraldPrimary : const Color(0xFF451A03),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: healthy ? AppColors.goldPrimary : AppColors.warning,
          width: 1.2,
        ),
      ),
      child: Row(
        children: [
          Icon(
            healthy ? Icons.verified_rounded : Icons.warning_amber_rounded,
            color: AppColors.goldBright,
            size: 32,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  healthy
                      ? 'جميع إعدادات الأذان والإقامة جاهزة ١٠٠٪'
                      : 'يوجد ${status.issueCount} إعداد يحتاج إلى تفعيل لضمان دقة الأذان',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'المنبّهات المجدولة للأيام الـ ٧ القادمة: ${status.scheduledCount} منبّه',
                  style: const TextStyle(
                    color: Color(0xFFD6EDE4),
                    fontSize: 12.5,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _CheckItemCard extends StatelessWidget {
  const _CheckItemCard({
    required this.number,
    required this.title,
    required this.subtitle,
    required this.passed,
    required this.actionLabel,
    required this.onAction,
  });

  final String number;
  final String title;
  final String subtitle;
  final bool passed;
  final String actionLabel;
  final VoidCallback onAction;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Row(
          children: [
            Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                color: passed
                    ? AppColors.success.withValues(alpha: 0.14)
                    : AppColors.danger.withValues(alpha: 0.14),
                shape: BoxShape.circle,
              ),
              alignment: Alignment.center,
              child: Icon(
                passed ? Icons.check_rounded : Icons.priority_high_rounded,
                size: 20,
                color: passed ? AppColors.success : AppColors.danger,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '$number. $title',
                    style: const TextStyle(
                      fontSize: 14.5,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    style: TextStyle(
                      fontSize: 12.5,
                      height: 1.35,
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
            if (!passed) ...[
              const SizedBox(width: 8),
              FilledButton.tonal(
                onPressed: onAction,
                child: Text(actionLabel),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _BrandGuideCard extends StatelessWidget {
  const _BrandGuideCard({required this.manufacturer});

  final String manufacturer;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final m = manufacturer.toLowerCase();
    final String tip;
    if (m.contains('xiaomi') || m.contains('redmi') || m.contains('poco')) {
      tip =
          'على هواتف شاومي (MIUI / HyperOS): افتح معلومات التطبيق ← فعّل «التشغيل التلقائي AutoStart» ← واجعل موفر البطارية «لا توجد قيود».';
    } else if (m.contains('samsung')) {
      tip =
          'على هواتف سامسونج (One UI): افتح معلومات التطبيق ← البطارية ← اختر «غير مقيّد Unrestricted».';
    } else if (m.contains('oppo') || m.contains('realme') || m.contains('oneplus')) {
      tip =
          'على هواتف أوبو / ريلمي / ون بلس: افتح معلومات التطبيق ← استخدام البطارية ← فعّل «السماح بالنشاط في الخلفية» و«التشغيل التلقائي».';
    } else {
      tip =
          'نصيحة عامة (${manufacturer.isEmpty ? "Android" : manufacturer}): تأكد من وضع البطارية «غير مقيّد» وعدم إغلاق التطبيق قسرياً من الإعدادات.';
    }

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(
              Icons.phone_android_rounded,
              color: theme.colorScheme.primary,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                tip,
                style: TextStyle(
                  fontSize: 12.5,
                  height: 1.45,
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
