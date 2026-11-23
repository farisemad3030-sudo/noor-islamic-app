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
                                  displayStyle: settings.adhanDisplayStyle,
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

class _PerPrayerSettingsCard extends StatelessWidget {
  const _PerPrayerSettingsCard({
    required this.prayer,
    required this.config,
    required this.onChanged,
  });

  final FardPrayer prayer;
  final PerPrayerConfig config;
  final ValueChanged<PerPrayerConfig> onChanged;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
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
                'تفعيل الأذان الكامل (حتى مع قفل الشاشة)',
                style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700),
              ),
              value: config.adhanEnabled,
              onChanged: (v) => onChanged(config.copyWith(adhanEnabled: v)),
            ),
            if (config.adhanEnabled)
              DropdownButtonFormField<String>(
                initialValue: config.adhanSound,
                isExpanded: true,
                decoration: const InputDecoration(
                  labelText: 'صوت الأذان',
                  isDense: true,
                ),
                items: [
                  for (final s in [
                    AdhanSoundOption.adhanFull,
                    AdhanSoundOption.adhanShort,
                  ])
                    DropdownMenuItem(
                      value: s.key,
                      child: Text(s.titleAr, style: const TextStyle(fontSize: 13)),
                    ),
                ],
                onChanged: (v) {
                  if (v != null) onChanged(config.copyWith(adhanSound: v));
                },
              ),
            const SizedBox(height: 6),
            // Iqama toggle & offset
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(
                'منبّه الإقامة (بعد الأذان بـ ${config.iqamaOffsetMin} دقيقة)',
                style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700),
              ),
              value: config.iqamaEnabled,
              onChanged: (v) => onChanged(config.copyWith(iqamaEnabled: v)),
            ),
            if (config.iqamaEnabled)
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
