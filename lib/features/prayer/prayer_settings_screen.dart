import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_colors.dart';
import 'prayer_models.dart';
import 'prayer_providers.dart';

class PrayerSettingsScreen extends ConsumerStatefulWidget {
  const PrayerSettingsScreen({super.key});

  @override
  ConsumerState<PrayerSettingsScreen> createState() =>
      _PrayerSettingsScreenState();
}

class _PrayerSettingsScreenState extends ConsumerState<PrayerSettingsScreen> {
  bool _gpsLoading = false;

  Future<String?> _showSoundPicker(
    BuildContext context, {
    required String title,
    required List<AdhanSoundOption> options,
    required String? selectedKey,
  }) {
    return showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => _SoundPickerSheet(
        title: title,
        options: options,
        selectedKey: selectedKey,
      ),
    );
  }

  Future<void> _showCityPicker(
    BuildContext context,
    List<CityOption> cities,
    PrayerSettings current,
  ) async {
    final chosen = await showModalBottomSheet<CityOption>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => _CityPickerSheet(
        cities: cities,
        selectedId: current.cityId,
      ),
    );
    if (chosen != null) {
      await ref.read(prayerSettingsProvider.notifier).selectCity(chosen);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final settings = ref.watch(prayerSettingsProvider);
    final citiesAsync = ref.watch(citiesListProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('إعدادات المواقيت والأذان والإقامة'),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
        children: [
          // 1. Location Card
          Text(
            'الموقع الجغرافي',
            style: theme.textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w800,
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 8),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(
                        Icons.location_on_rounded,
                        color: theme.colorScheme.primary,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '${settings.cityName}، ${settings.countryName}',
                              style: const TextStyle(
                                fontSize: 15.5,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            Text(
                              'إحداثيات: ${settings.latitude.toStringAsFixed(3)}° شمالاً، ${settings.longitude.toStringAsFixed(3)}° شرقاً',
                              style: TextStyle(
                                fontSize: 12,
                                color: theme.colorScheme.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: FilledButton.tonalIcon(
                          onPressed: () {
                            final cities = citiesAsync.value ?? const [];
                            if (cities.isNotEmpty) {
                              _showCityPicker(context, cities, settings);
                            }
                          },
                          icon: const Icon(Icons.location_city_rounded),
                          label: const Text('اختيار المدينة يدوياً'),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: FilledButton.icon(
                          onPressed: _gpsLoading
                              ? null
                              : () async {
                                  setState(() => _gpsLoading = true);
                                  final msg = await ref
                                      .read(prayerSettingsProvider.notifier)
                                      .refreshFromGps();
                                  if (!context.mounted) return;
                                  setState(() => _gpsLoading = false);
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    SnackBar(
                                      content: Text(msg),
                                      behavior: SnackBarBehavior.floating,
                                    ),
                                  );
                                },
                          icon: _gpsLoading
                              ? const SizedBox(
                                  width: 16,
                                  height: 16,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                )
                              : const Icon(Icons.my_location_rounded),
                          label: const Text('تحديد عبر GPS'),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 18),

          // 2. Global Calculation & DST & Hijri Settings
          Text(
            'طريقة الحساب والتوقيت الصيفي والهجري',
            style: theme.textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w800,
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 8),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'هيئة الحساب الفلكي',
                    style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w800),
                  ),
                  const SizedBox(height: 6),
                  DropdownButtonFormField<PrayerCalcMethod>(
                    initialValue: settings.method,
                    isExpanded: true,
                    items: [
                      for (final m in PrayerCalcMethod.values)
                        DropdownMenuItem(
                          value: m,
                          child: Text(
                            m.titleAr,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 13.5),
                          ),
                        ),
                    ],
                    onChanged: (next) {
                      if (next != null) {
                        ref
                            .read(prayerSettingsProvider.notifier)
                            .updateSettings(settings.copyWith(method: next));
                      }
                    },
                  ),
                  const SizedBox(height: 14),
                  const Text(
                    'مذهب حساب العصر',
                    style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w800),
                  ),
                  const SizedBox(height: 6),
                  SegmentedButton<AsrMadhab>(
                    segments: [
                      for (final m in AsrMadhab.values)
                        ButtonSegment(
                          value: m,
                          label: Text(
                            m == AsrMadhab.shafi ? 'الشافعي (مصر)' : 'الحنفي',
                          ),
                        ),
                    ],
                    selected: {settings.madhab},
                    onSelectionChanged: (sel) {
                      ref
                          .read(prayerSettingsProvider.notifier)
                          .updateSettings(settings.copyWith(madhab: sel.first));
                    },
                  ),
                  const SizedBox(height: 14),
                  const Text(
                    'تعديل التوقيت الصيفي / الشتوي يدوياً (عند تغيّر مفاجئ)',
                    style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w800),
                  ),
                  const SizedBox(height: 6),
                  SegmentedButton<int>(
                    segments: const [
                      ButtonSegment(value: -1, label: Text('-١ ساعة')),
                      ButtonSegment(value: 0, label: Text('تلقائي (٠)')),
                      ButtonSegment(value: 1, label: Text('+١ ساعة')),
                    ],
                    selected: {settings.dstOffsetHours},
                    onSelectionChanged: (sel) {
                      ref.read(prayerSettingsProvider.notifier).updateSettings(
                            settings.copyWith(dstOffsetHours: sel.first),
                          );
                    },
                  ),
                  const SizedBox(height: 14),
                  const Text(
                    'تعديل التاريخ الهجري حسب رؤية الهلال (أيام)',
                    style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w800),
                  ),
                  const SizedBox(height: 6),
                  SegmentedButton<int>(
                    segments: const [
                      ButtonSegment(value: -2, label: Text('-٢')),
                      ButtonSegment(value: -1, label: Text('-١')),
                      ButtonSegment(value: 0, label: Text('٠')),
                      ButtonSegment(value: 1, label: Text('+١')),
                      ButtonSegment(value: 2, label: Text('+٢')),
                    ],
                    selected: {settings.hijriOffsetDays},
                    onSelectionChanged: (sel) {
                      ref.read(prayerSettingsProvider.notifier).updateSettings(
                            settings.copyWith(hijriOffsetDays: sel.first),
                          );
                    },
                  ),
                  const SizedBox(height: 14),
                  const Text(
                    'قاعدة خطوط العرض العليا',
                    style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w800),
                  ),
                  const SizedBox(height: 6),
                  DropdownButtonFormField<HighLatRuleOption>(
                    initialValue: settings.highLatRule,
                    isExpanded: true,
                    items: [
                      for (final r in HighLatRuleOption.values)
                        DropdownMenuItem(
                          value: r,
                          child: Text(r.titleAr, style: const TextStyle(fontSize: 13.5)),
                        ),
                    ],
                    onChanged: (next) {
                      if (next != null) {
                        ref.read(prayerSettingsProvider.notifier).updateSettings(
                              settings.copyWith(highLatRule: next),
                            );
                      }
                    },
                  ),
                  const SizedBox(height: 8),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text(
                      'إشعار العد التنازلي المستمر للصلاة القادمة',
                      style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
                    ),
                    subtitle: const Text(
                      'يعرض الوقت المتبقي في شريط الإشعارات بدون استهلاك للبطارية',
                      style: TextStyle(fontSize: 12),
                    ),
                    value: settings.countdownNotifEnabled,
                    onChanged: (val) {
                      ref.read(prayerSettingsProvider.notifier).updateSettings(
                            settings.copyWith(countdownNotifEnabled: val),
                          );
                    },
                  ),
                  const Divider(height: 16),
                  const Text(
                    'شكل تنبيه الأذان',
                    style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    settings.adhanDisplayStyle == AdhanDisplayStyle.banner
                        ? 'إشعار علوي مختصر أعلى الشاشة مع أزرار (صلّيت / إيقاف) دون مقاطعة ما تشاهده.'
                        : 'شاشة كاملة تظهر حتى مع قفل الهاتف لتنبيه واضح لصلاة الفجر وغيرها.',
                    style: TextStyle(
                      fontSize: 12,
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 10),
                  SegmentedButton<AdhanDisplayStyle>(
                    segments: const [
                      ButtonSegment(
                        value: AdhanDisplayStyle.fullscreen,
                        icon: Icon(Icons.fullscreen_rounded),
                        label: Text('شاشة كاملة'),
                      ),
                      ButtonSegment(
                        value: AdhanDisplayStyle.banner,
                        icon: Icon(Icons.notifications_active_outlined),
                        label: Text('إشعار علوي'),
                      ),
                    ],
                    selected: {settings.adhanDisplayStyle},
                    onSelectionChanged: (sel) {
                      ref.read(prayerSettingsProvider.notifier).updateSettings(
                            settings.copyWith(adhanDisplayStyle: sel.first),
                          );
                    },
                  ),
                  const SizedBox(height: 10),
                  // Visual preview of chosen Adhan alert style
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: settings.adhanDisplayStyle ==
                              AdhanDisplayStyle.banner
                          ? theme.colorScheme.surfaceContainerHighest
                          : AppColors.emeraldDeep,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: AppColors.goldPrimary.withValues(alpha: 0.45),
                      ),
                    ),
                    child: settings.adhanDisplayStyle ==
                            AdhanDisplayStyle.banner
                        ? Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  const Icon(
                                    Icons.notifications_active_rounded,
                                    size: 16,
                                    color: AppColors.goldPrimary,
                                  ),
                                  const SizedBox(width: 6),
                                  const Text(
                                    'نور · الآن',
                                    style: TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  const Spacer(),
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 6,
                                      vertical: 1,
                                    ),
                                    decoration: BoxDecoration(
                                      color: AppColors.goldPrimary
                                          .withValues(alpha: 0.2),
                                      borderRadius: BorderRadius.circular(6),
                                    ),
                                    child: const Text(
                                      'إشعار علوي',
                                      style: TextStyle(
                                        fontSize: 10,
                                        fontWeight: FontWeight.w700,
                                        color: AppColors.goldPrimary,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 6),
                              const Text(
                                'حان الآن أذان العصر',
                                style: TextStyle(
                                  fontWeight: FontWeight.w800,
                                  fontSize: 13.5,
                                ),
                              ),
                              Text(
                                'حيّ على الصلاة · حيّ على الفلاح',
                                style: TextStyle(
                                  fontSize: 12,
                                  color: theme.colorScheme.onSurfaceVariant,
                                ),
                              ),
                              const SizedBox(height: 8),
                              Row(
                                children: [
                                  Text(
                                    'صلّيت ✓',
                                    style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w800,
                                      color: theme.colorScheme.primary,
                                    ),
                                  ),
                                  const SizedBox(width: 18),
                                  Text(
                                    'إيقاف الأذان',
                                    style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w800,
                                      color: theme.colorScheme.error,
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          )
                        : const Row(
                            children: [
                              Icon(
                                Icons.mosque_rounded,
                                color: AppColors.goldBright,
                                size: 28,
                              ),
                              SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      'شاشة الأذان الكاملة',
                                      style: TextStyle(
                                        color: Colors.white,
                                        fontWeight: FontWeight.w800,
                                        fontSize: 13.5,
                                      ),
                                    ),
                                    Text(
                                      'تظهر بملء الشاشة وفوق شاشة القفل مع زري (صلّيت / إيقاف)',
                                      style: TextStyle(
                                        color: Colors.white70,
                                        fontSize: 11.5,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: () {
                            ref.read(adhanBridgeProvider).triggerTestAlarm(
                                  type: AlarmEventType.adhan,
                                  prayer: FardPrayer.asr,
                                  sound:
                                      settings.configFor(FardPrayer.asr).adhanSound,
                                  displayStyle: settings.adhanDisplayStyle,
                                  audioMode: settings.adhanAudioMode,
                                  delaySeconds: 0,
                                );
                          },
                          icon: const Icon(Icons.play_arrow_rounded, size: 18),
                          label: Text(
                            'تجربة (${settings.adhanDisplayStyle.titleAr})',
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      OutlinedButton.icon(
                        onPressed: () =>
                            ref.read(adhanBridgeProvider).stopPlayback(),
                        icon: const Icon(Icons.stop_rounded, size: 18),
                        label: const Text('إيقاف'),
                      ),
                    ],
                  ),
                  const Divider(height: 22),
                  const Text(
                    'سلوك صوت الأذان مع صامت الهاتف',
                    style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    switch (settings.adhanAudioMode) {
                      AdhanAudioMode.respectSilent =>
                        'يحترم وضع الصامت والاهتزاز وعدم الإزعاج (مناسب للمحاضرات والعمل — يظهر إشعار هادئ بدون صوت عند كتم الهاتف).',
                      AdhanAudioMode.fajrAlarmOnly =>
                        'يتجاوز الصامت لصلاة الفجر فقط كمنبّه للاستيقاظ، ويحترم الوضع الصامت في باقي الصلوات.',
                      AdhanAudioMode.alwaysAlarm =>
                        'يعمل كمنبّه في جميع الصلوات حتى مع تفعيل الوضع الصامت.',
                    },
                    style: TextStyle(
                      fontSize: 12,
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 10),
                  SegmentedButton<AdhanAudioMode>(
                    segments: const [
                      ButtonSegment(
                        value: AdhanAudioMode.respectSilent,
                        label: Text(
                          'يحترم الصامت',
                          style: TextStyle(fontSize: 12),
                        ),
                      ),
                      ButtonSegment(
                        value: AdhanAudioMode.fajrAlarmOnly,
                        label: Text(
                          'الفجر كمنبّه',
                          style: TextStyle(fontSize: 12),
                        ),
                      ),
                      ButtonSegment(
                        value: AdhanAudioMode.alwaysAlarm,
                        label: Text(
                          'منبّه للكل',
                          style: TextStyle(fontSize: 12),
                        ),
                      ),
                    ],
                    selected: {settings.adhanAudioMode},
                    onSelectionChanged: (sel) {
                      ref.read(prayerSettingsProvider.notifier).updateSettings(
                            settings.copyWith(adhanAudioMode: sel.first),
                          );
                    },
                  ),
                  const Divider(height: 22),
                  const Text(
                    'صوت الأذان والإقامة لجميع الصلوات',
                    style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'جرّب الأصوات مباشرة قبل الاختيار، وطبّقها على جميع الصلوات بضغطة واحدة (أو خصّص كل صلاة بالأسفل).',
                    style: TextStyle(
                      fontSize: 12,
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 10),
                  _SoundSelectorTile(
                    icon: Icons.mosque_rounded,
                    label: 'صوت الأذان للجميع',
                    valueLabel: settings.uniformAdhanSound == null
                        ? 'مخصّص لكل صلاة على حدة'
                        : AdhanSoundOption.fromKey(settings.uniformAdhanSound)
                            .titleAr,
                    subtitle: settings.uniformAdhanSound == null
                        ? 'اضغط لتوحيد صوت الأذان لجميع الصلوات الخمس'
                        : AdhanSoundOption.fromKey(settings.uniformAdhanSound)
                            .subtitleAr,
                    onTap: () async {
                      final chosen = await _showSoundPicker(
                        context,
                        title: 'اختر صوت الأذان لجميع الصلوات',
                        options: AdhanSoundOption.adhanChoices,
                        selectedKey: settings.uniformAdhanSound,
                      );
                      if (chosen == null || !context.mounted) return;
                      await ref
                          .read(prayerSettingsProvider.notifier)
                          .updateSettings(
                            settings.withAllPrayersAdhanSound(chosen),
                          );
                      if (!context.mounted) return;
                      final opt = AdhanSoundOption.fromKey(chosen);
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text(
                            'تم تطبيق «${opt.titleAr}» على جميع الصلوات',
                          ),
                          duration: const Duration(seconds: 2),
                        ),
                      );
                    },
                  ),
                  const SizedBox(height: 8),
                  _SoundSelectorTile(
                    icon: Icons.notifications_active_rounded,
                    label: 'صوت الإقامة للجميع',
                    valueLabel: settings.uniformIqamaSound == null
                        ? 'مخصّص لكل صلاة على حدة'
                        : AdhanSoundOption.fromKey(settings.uniformIqamaSound)
                            .titleAr,
                    subtitle: settings.uniformIqamaSound == null
                        ? 'اضغط لتوحيد صوت الإقامة لجميع الصلوات الخمس'
                        : AdhanSoundOption.fromKey(settings.uniformIqamaSound)
                            .subtitleAr,
                    onTap: () async {
                      final chosen = await _showSoundPicker(
                        context,
                        title: 'اختر صوت الإقامة لجميع الصلوات',
                        options: AdhanSoundOption.iqamaChoices,
                        selectedKey: settings.uniformIqamaSound,
                      );
                      if (chosen == null || !context.mounted) return;
                      await ref
                          .read(prayerSettingsProvider.notifier)
                          .updateSettings(
                            settings.withAllPrayersIqamaSound(chosen),
                          );
                      if (!context.mounted) return;
                      final opt = AdhanSoundOption.fromKey(chosen);
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text(
                            'تم تطبيق «${opt.titleAr}» لصوت الإقامة لجميع الصلوات',
                          ),
                          duration: const Duration(seconds: 2),
                        ),
                      );
                    },
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 18),

          // 3. Per-Prayer Adhan, Iqama, Pre-Adhan & Minute Adjustment
          Text(
            'تخصيص الأذان والإقامة لكل صلاة',
            style: theme.textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w800,
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 8),
          for (final prayer in FardPrayer.values) ...[
            _PerPrayerSettingsCard(
              prayer: prayer,
              config: settings.configFor(prayer),
              onPickSound: (title, options, selectedKey) => _showSoundPicker(
                context,
                title: title,
                options: options,
                selectedKey: selectedKey,
              ),
              onChanged: (updated) {
                ref.read(prayerSettingsProvider.notifier).updateSettings(
                      settings.updatePrayer(prayer, (_) => updated),
                    );
              },
            ),
            const SizedBox(height: 10),
          ],
        ],
      ),
    );
  }
}

typedef _SoundPickerCallback = Future<String?> Function(
  String title,
  List<AdhanSoundOption> options,
  String? selectedKey,
);

class _PerPrayerSettingsCard extends StatelessWidget {
  const _PerPrayerSettingsCard({
    required this.prayer,
    required this.config,
    required this.onPickSound,
    required this.onChanged,
  });

  final FardPrayer prayer;
  final PerPrayerConfig config;
  final _SoundPickerCallback onPickSound;
  final ValueChanged<PerPrayerConfig> onChanged;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final adhanOpt = AdhanSoundOption.fromKey(config.adhanSound);
    final iqamaOpt = AdhanSoundOption.fromKey(config.iqamaSound);

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.mosque_outlined, color: theme.colorScheme.primary),
                const SizedBox(width: 8),
                Text(
                  'صلاة ${prayer.titleAr}',
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const Spacer(),
                Text(
                  'تعديل الدقائق: ${config.minuteAdjustment >= 0 ? "+${config.minuteAdjustment}" : config.minuteAdjustment} د',
                  style: TextStyle(
                    fontSize: 12,
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
            const Divider(height: 16),
            // Adhan toggle & sound
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text(
                'تفعيل الأذان (حتى مع قفل الشاشة)',
                style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700),
              ),
              value: config.adhanEnabled,
              onChanged: (v) => onChanged(config.copyWith(adhanEnabled: v)),
            ),
            if (config.adhanEnabled)
              _SoundSelectorTile(
                icon: Icons.music_note_rounded,
                label: 'صوت الأذان',
                valueLabel: adhanOpt.titleAr,
                subtitle: adhanOpt.subtitleAr,
                compact: true,
                onTap: () async {
                  final chosen = await onPickSound(
                    'صوت أذان ${prayer.titleAr}',
                    AdhanSoundOption.adhanChoices,
                    config.adhanSound,
                  );
                  if (chosen != null) {
                    onChanged(config.copyWith(adhanSound: chosen));
                  }
                },
              ),
            const SizedBox(height: 6),
            // Iqama toggle & offset & sound
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(
                'منبّه الإقامة (بعد الأذان بـ ${config.iqamaOffsetMin} دقيقة)',
                style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700),
              ),
              value: config.iqamaEnabled,
              onChanged: (v) => onChanged(config.copyWith(iqamaEnabled: v)),
            ),
            if (config.iqamaEnabled) ...[
              Row(
                children: [
                  const Text('وقت انتظار الإقامة:', style: TextStyle(fontSize: 12.5)),
                  Expanded(
                    child: Slider(
                      min: 5,
                      max: 45,
                      divisions: 8,
                      label: '${config.iqamaOffsetMin} د',
                      value: config.iqamaOffsetMin.toDouble().clamp(5, 45),
                      onChanged: (v) =>
                          onChanged(config.copyWith(iqamaOffsetMin: v.round())),
                    ),
                  ),
                  Text(
                    '${config.iqamaOffsetMin} د',
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                ],
              ),
              _SoundSelectorTile(
                icon: Icons.notifications_active_outlined,
                label: 'صوت الإقامة',
                valueLabel: iqamaOpt.titleAr,
                subtitle: iqamaOpt.subtitleAr,
                compact: true,
                onTap: () async {
                  final chosen = await onPickSound(
                    'صوت إقامة ${prayer.titleAr}',
                    AdhanSoundOption.iqamaChoices,
                    config.iqamaSound,
                  );
                  if (chosen != null) {
                    onChanged(config.copyWith(iqamaSound: chosen));
                  }
                },
              ),
            ],
            // Pre-Adhan alert toggle
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(
                'تنبيه قبل الأذان (${config.preAdhanOffsetMin} دقائق)',
                style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700),
              ),
              value: config.preAdhanEnabled,
              onChanged: (v) => onChanged(config.copyWith(preAdhanEnabled: v)),
            ),
            // Per-prayer ± minute adjustment
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text(
                  'ضبط يدوي للمسجد المحلي (± دقيقة):',
                  style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
                ),
                Row(
                  children: [
                    IconButton(
                      onPressed: config.minuteAdjustment > -15
                          ? () => onChanged(
                                config.copyWith(
                                  minuteAdjustment: config.minuteAdjustment - 1,
                                ),
                              )
                          : null,
                      icon: const Icon(Icons.remove_circle_outline_rounded),
                    ),
                    Text(
                      '${config.minuteAdjustment} د',
                      style: const TextStyle(fontWeight: FontWeight.w800),
                    ),
                    IconButton(
                      onPressed: config.minuteAdjustment < 15
                          ? () => onChanged(
                                config.copyWith(
                                  minuteAdjustment: config.minuteAdjustment + 1,
                                ),
                              )
                          : null,
                      icon: const Icon(Icons.add_circle_outline_rounded),
                    ),
                  ],
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _SoundSelectorTile extends StatelessWidget {
  const _SoundSelectorTile({
    required this.icon,
    required this.label,
    required this.valueLabel,
    required this.subtitle,
    required this.onTap,
    this.compact = false,
  });

  final IconData icon;
  final String label;
  final String valueLabel;
  final String subtitle;
  final VoidCallback onTap;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Material(
      color: theme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.45),
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: Padding(
          padding: EdgeInsets.symmetric(
            horizontal: 12,
            vertical: compact ? 10 : 12,
          ),
          child: Row(
            children: [
              Container(
                width: compact ? 34 : 38,
                height: compact ? 34 : 38,
                decoration: BoxDecoration(
                  color: theme.colorScheme.primaryContainer,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(
                  icon,
                  size: compact ? 18 : 20,
                  color: theme.colorScheme.onPrimaryContainer,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      label,
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      valueLabel,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: compact ? 13 : 13.5,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    Text(
                      subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 11,
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Icon(
                Icons.chevron_left_rounded,
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SoundPickerSheet extends ConsumerStatefulWidget {
  const _SoundPickerSheet({
    required this.title,
    required this.options,
    required this.selectedKey,
  });

  final String title;
  final List<AdhanSoundOption> options;
  final String? selectedKey;

  @override
  ConsumerState<_SoundPickerSheet> createState() => _SoundPickerSheetState();
}

class _SoundPickerSheetState extends ConsumerState<_SoundPickerSheet> {
  String? _playingKey;
  late final _bridge = ref.read(adhanBridgeProvider);

  @override
  void dispose() {
    if (_playingKey != null) {
      _bridge.stopPreview();
    }
    super.dispose();
  }

  Future<void> _togglePreview(String key) async {
    if (_playingKey == key) {
      setState(() => _playingKey = null);
      await _bridge.stopPreview();
    } else {
      setState(() => _playingKey = key);
      await _bridge.previewSound(key);
    }
  }

  Future<void> _select(String key) async {
    if (_playingKey != null) {
      _playingKey = null;
      await _bridge.stopPreview();
    }
    if (mounted) {
      Navigator.of(context).pop(key);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                margin: const EdgeInsets.only(bottom: 12),
                decoration: BoxDecoration(
                  color: theme.colorScheme.outlineVariant,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            Row(
              children: [
                Expanded(
                  child: Text(
                    widget.title,
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                if (_playingKey != null)
                  TextButton.icon(
                    onPressed: () => _togglePreview(_playingKey!),
                    icon: const Icon(Icons.stop_circle_outlined, size: 18),
                    label: const Text('إيقاف المعاينة'),
                  ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              'اضغط على أيقونة السماعة لتجربة الصوت قبل اختياره.',
              style: TextStyle(
                fontSize: 12,
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 12),
            Flexible(
              child: ListView.separated(
                shrinkWrap: true,
                itemCount: widget.options.length,
                separatorBuilder: (_, _) => const SizedBox(height: 8),
                itemBuilder: (context, index) {
                  final opt = widget.options[index];
                  final isSelected = opt.key == widget.selectedKey;
                  final isPlaying = opt.key == _playingKey;
                  return Material(
                    color: isSelected
                        ? theme.colorScheme.primaryContainer.withValues(alpha: 0.65)
                        : theme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.4),
                    borderRadius: BorderRadius.circular(14),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(14),
                      onTap: () => _select(opt.key),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 10,
                        ),
                        child: Row(
                          children: [
                            IconButton.filledTonal(
                              tooltip: isPlaying ? 'إيقاف الصوت' : 'استماع للمعاينة',
                              style: IconButton.styleFrom(
                                backgroundColor: isPlaying
                                    ? theme.colorScheme.errorContainer
                                    : theme.colorScheme.primaryContainer,
                                foregroundColor: isPlaying
                                    ? theme.colorScheme.onErrorContainer
                                    : theme.colorScheme.onPrimaryContainer,
                              ),
                              icon: Icon(
                                isPlaying
                                    ? Icons.stop_rounded
                                    : Icons.volume_up_rounded,
                              ),
                              onPressed: () => _togglePreview(opt.key),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    opt.titleAr,
                                    style: TextStyle(
                                      fontSize: 14,
                                      fontWeight: isSelected
                                          ? FontWeight.w800
                                          : FontWeight.w700,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    opt.subtitleAr,
                                    style: TextStyle(
                                      fontSize: 11.5,
                                      color: theme.colorScheme.onSurfaceVariant,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            if (isSelected)
                              Icon(
                                Icons.check_circle_rounded,
                                color: theme.colorScheme.primary,
                              ),
                          ],
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _CityPickerSheet extends StatefulWidget {
  const _CityPickerSheet({
    required this.cities,
    required this.selectedId,
  });

  final List<CityOption> cities;
  final String selectedId;

  @override
  State<_CityPickerSheet> createState() => _CityPickerSheetState();
}

class _CityPickerSheetState extends State<_CityPickerSheet> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final filtered = widget.cities.where((c) {
      if (_query.trim().isEmpty) return true;
      return c.name.contains(_query) || c.country.contains(_query);
    }).toList();

    return SafeArea(
      child: Padding(
        padding: EdgeInsets.only(
          left: 16,
          right: 16,
          top: 16,
          bottom: MediaQuery.viewInsetsOf(context).bottom + 16,
        ),
        child: SizedBox(
          height: 460,
          child: Column(
            children: [
              TextField(
                decoration: const InputDecoration(
                  prefixIcon: Icon(Icons.search_rounded),
                  hintText: 'ابحث عن مدينتك (مثل: القاهرة، الإسكندرية، مكة)...',
                  border: OutlineInputBorder(),
                ),
                onChanged: (v) => setState(() => _query = v),
              ),
              const SizedBox(height: 12),
              Expanded(
                child: ListView.separated(
                  itemCount: filtered.length,
                  separatorBuilder: (_, _) => const Divider(height: 1),
                  itemBuilder: (context, index) {
                    final city = filtered[index];
                    final selected = city.id == widget.selectedId;
                    return ListTile(
                      title: Text(
                        city.name,
                        style: TextStyle(
                          fontWeight:
                              selected ? FontWeight.w800 : FontWeight.w600,
                        ),
                      ),
                      subtitle: Text(city.country),
                      trailing: selected
                          ? const Icon(Icons.check_circle_rounded)
                          : null,
                      onTap: () => Navigator.of(context).pop(city),
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
