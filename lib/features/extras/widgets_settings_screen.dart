import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_colors.dart';
import '../azkar/azkar_models.dart';
import '../azkar/azkar_providers.dart';
import '../prayer/prayer_models.dart';
import '../prayer/prayer_providers.dart';
import '../prayer/prayer_times_service.dart';
import 'extras_models.dart';
import 'widget_bridge.dart';

class WidgetsSettingsScreen extends ConsumerStatefulWidget {
  const WidgetsSettingsScreen({super.key});

  @override
  ConsumerState<WidgetsSettingsScreen> createState() =>
      _WidgetsSettingsScreenState();
}

class _WidgetsSettingsScreenState extends ConsumerState<WidgetsSettingsScreen> {
  static const _bridge = WidgetBridgeClient();
  HomeWidgetConfig _config = const HomeWidgetConfig();
  bool _syncedAzkar = false;

  static const _zikrModes = <(String, String)>[
    ('auto', 'تلقائي حسب الوقت (صباح / مساء / نوم)'),
    ('morning', 'أذكار الصباح دائماً'),
    ('evening', 'أذكار المساء دائماً'),
    ('sleep', 'أذكار النوم دائماً'),
    ('after_prayer', 'أذكار بعد الصلاة دائماً'),
    ('tasbeeh', 'تسبيح وذكر عام'),
  ];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final cfg = await _bridge.getConfig();
    if (!mounted) return;
    setState(() {
      _config = cfg;
    });
  }

  Future<void> _updateConfig(HomeWidgetConfig next) async {
    setState(() => _config = next);
    await _bridge.saveConfig(next);
  }

  void _syncVerifiedAzkarOnce(AzkarDataset dataset) {
    if (_syncedAzkar) return;
    _syncedAzkar = true;

    List<Map<String, dynamic>> extractByRank(int rank, String fallbackLabel) {
      final cat = dataset.categories.where((c) => c.featuredRank == rank);
      if (cat.isEmpty) return const [];
      final chosen = cat.first;
      return chosen.items
          .take(20)
          .map(
            (i) => {
              'category': fallbackLabel,
              'text': i.text,
              'count': i.count,
            },
          )
          .toList(growable: false);
    }

    final pools = <String, List<Map<String, dynamic>>>{
      'morning': extractByRank(1, 'أذكار الصباح'),
      'evening': extractByRank(2, 'أذكار المساء'),
      'sleep': extractByRank(3, 'أذكار النوم'),
      'after_prayer': extractByRank(5, 'أذكار بعد الصلاة'),
      'tasbeeh': TasbeehState.builtInPhrases
          .map(
            (p) => {
              'category': 'تسبيح وذكر',
              'text': p.text,
              'count': p.defaultTarget,
            },
          )
          .toList(growable: false),
    };
    _bridge.syncAzkarPools(pools);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final prayerSettings = ref.watch(prayerSettingsProvider);
    final prayerService = ref.watch(prayerTimesServiceProvider);
    final azkarAsync = ref.watch(azkarDatasetProvider);
    final azkarData = azkarAsync.asData?.value;
    if (azkarData != null) {
      _syncVerifiedAzkarOnce(azkarData);
    }

    final now = DateTime.now();
    final todaySchedule = prayerService.computeDay(now, prayerSettings);
    final nextInfo = prayerService.resolveNextPrayer(now, prayerSettings);
    final isWidgetDark = _config.theme != 'light';

    return Scaffold(
      appBar: AppBar(
        title: const Text('ودجت الشاشة الرئيسية'),
      ),
      body: ListView(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 28),
              children: [
                Text(
                  'معاينة الودجت كما ستظهر خارج التطبيق',
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w800,
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 10),

                // Preview 1: Next Prayer & Live Timer Widget
                _PrayerWidgetPreview(
                  isDark: isWidgetDark,
                  cityName: prayerSettings.cityName,
                  nextInfo: nextInfo,
                  schedule: todaySchedule,
                  showStrip: _config.showPrayersStrip,
                ),
                const SizedBox(height: 10),
                FilledButton.icon(
                  onPressed: () async {
                    final ok = await _bridge.pinPrayerWidget();
                    if (!context.mounted) return;
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text(
                          ok
                              ? 'اختر «إضافة» لتثبيت ودجت الصلاة والعد التنازلي على الشاشة الرئيسية'
                              : 'اضغط مطولاً على الشاشة الرئيسية ← الأدوات (Widgets) ← نور',
                        ),
                      ),
                    );
                  },
                  icon: const Icon(Icons.add_to_home_screen_rounded),
                  label: const Text('إضافة ودجت الصلاة والعد التنازلي للشاشة'),
                ),

                const SizedBox(height: 18),

                // Preview 2: Daily Zikr Widget
                _ZikrWidgetPreview(
                  isDark: isWidgetDark,
                  zikrMode: _config.zikrMode,
                ),
                const SizedBox(height: 10),
                FilledButton.tonalIcon(
                  onPressed: () async {
                    final ok = await _bridge.pinZikrWidget();
                    if (!context.mounted) return;
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text(
                          ok
                              ? 'اختر «إضافة» لتثبيت ودجت الأذكار اليومية على الشاشة الرئيسية'
                              : 'اضغط مطولاً على الشاشة الرئيسية ← الأدوات (Widgets) ← نور',
                        ),
                      ),
                    );
                  },
                  icon: const Icon(Icons.widgets_outlined),
                  label: const Text('إضافة ودجت الأذكار اليومية للشاشة'),
                ),

                const SizedBox(height: 22),

                // Customization Controls
                Text(
                  'تخصيص مظهر ومحتوى الودجت',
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
                          'لون الودجت',
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const SizedBox(height: 8),
                        SegmentedButton<String>(
                          segments: const [
                            ButtonSegment(
                              value: 'dark',
                              icon: Icon(Icons.dark_mode_rounded),
                              label: Text('داكن زمردي'),
                            ),
                            ButtonSegment(
                              value: 'light',
                              icon: Icon(Icons.light_mode_rounded),
                              label: Text('فاتح ورقي'),
                            ),
                          ],
                          selected: {_config.theme},
                          onSelectionChanged: (sel) => _updateConfig(
                            _config.copyWith(theme: sel.first),
                          ),
                        ),
                        const Divider(height: 22),
                        SwitchListTile(
                          contentPadding: EdgeInsets.zero,
                          title: const Text(
                            'عرض شريط الصلوات الخمس أسفل العداد',
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          subtitle: const Text(
                            'يعرض مواقيت الفجر والظهر والعصر والمغرب والعشاء داخل ودجت الصلاة',
                            style: TextStyle(fontSize: 12),
                          ),
                          value: _config.showPrayersStrip,
                          onChanged: (v) => _updateConfig(
                            _config.copyWith(showPrayersStrip: v),
                          ),
                        ),
                        const Divider(height: 22),
                        const Text(
                          'الأذكار التي تظهر في ودجت الأذكار',
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const SizedBox(height: 8),
                        DropdownButtonFormField<String>(
                          initialValue: _config.zikrMode,
                          isExpanded: true,
                          decoration: const InputDecoration(
                            border: OutlineInputBorder(),
                            isDense: true,
                          ),
                          items: [
                            for (final (key, label) in _zikrModes)
                              DropdownMenuItem(
                                value: key,
                                child: Text(label, style: const TextStyle(fontSize: 13.5)),
                              ),
                          ],
                          onChanged: (v) {
                            if (v != null) {
                              _updateConfig(_config.copyWith(zikrMode: v));
                            }
                          },
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
    );
  }
}

class _PrayerWidgetPreview extends StatelessWidget {
  const _PrayerWidgetPreview({
    required this.isDark,
    required this.cityName,
    required this.nextInfo,
    required this.schedule,
    required this.showStrip,
  });

  final bool isDark;
  final String cityName;
  final NextPrayerInfo nextInfo;
  final DailyPrayerSchedule schedule;
  final bool showStrip;

  @override
  Widget build(BuildContext context) {
    final bg = isDark
        ? const LinearGradient(
            colors: [Color(0xFF0E382A), Color(0xFF071C15)],
          )
        : const LinearGradient(
            colors: [Color(0xFFFBF8F0), Color(0xFFF4EFE2)],
          );
    final primaryText = isDark ? Colors.white : AppColors.emeraldPrimary;
    final secondaryText =
        isDark ? const Color(0xFFB8D4C9) : AppColors.lightTextSecondary;
    final goldText = isDark ? AppColors.goldBright : AppColors.goldDark;

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        gradient: bg,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: isDark
              ? AppColors.goldPrimary.withValues(alpha: 0.45)
              : AppColors.emeraldPrimary.withValues(alpha: 0.25),
        ),
      ),
      child: Column(
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'نور · $cityName',
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                    color: secondaryText,
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(
                  color: AppColors.goldPrimary.withValues(alpha: 0.2),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  'الصلاة القادمة',
                  style: TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w800,
                    color: isDark ? AppColors.goldBright : AppColors.emeraldPrimary,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'صلاة ${nextInfo.prayer.titleAr}',
                      style: TextStyle(
                        fontSize: 19,
                        fontWeight: FontWeight.w800,
                        color: primaryText,
                      ),
                    ),
                    Text(
                      PrayerTimesService.formatClockTimeAr(nextInfo.time),
                      style: TextStyle(fontSize: 12.5, color: secondaryText),
                    ),
                  ],
                ),
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    'المتبقي',
                    style: TextStyle(fontSize: 10.5, color: secondaryText),
                  ),
                  Text(
                    PrayerTimesService.formatCountdownLtr(nextInfo.remaining),
                    textDirection: TextDirection.ltr,
                    style: TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w800,
                      color: goldText,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ],
              ),
            ],
          ),
          if (showStrip) ...[
            const SizedBox(height: 10),
            Row(
              children: [
                for (final p in FardPrayer.values)
                  Expanded(
                    child: Column(
                      children: [
                        Text(
                          p.titleAr,
                          style: TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.w700,
                            color: secondaryText,
                          ),
                        ),
                        Text(
                          PrayerTimesService.formatClockTimeAr(
                            schedule.timeFor(p),
                          ).replaceAll(' ص', '').replaceAll(' م', ''),
                          style: TextStyle(fontSize: 10, color: primaryText),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _ZikrWidgetPreview extends StatelessWidget {
  const _ZikrWidgetPreview({
    required this.isDark,
    required this.zikrMode,
  });

  final bool isDark;
  final String zikrMode;

  @override
  Widget build(BuildContext context) {
    final bg = isDark
        ? const LinearGradient(
            colors: [Color(0xFF0E382A), Color(0xFF071C15)],
          )
        : const LinearGradient(
            colors: [Color(0xFFFBF8F0), Color(0xFFF4EFE2)],
          );
    final titleColor = isDark ? AppColors.goldBright : AppColors.emeraldPrimary;
    final bodyColor = isDark ? const Color(0xFFF5F3EC) : AppColors.lightTextPrimary;

    final title = switch (zikrMode) {
      'morning' => 'أذكار الصباح',
      'evening' => 'أذكار المساء',
      'sleep' => 'أذكار النوم',
      'after_prayer' => 'أذكار بعد الصلاة',
      'tasbeeh' => 'تسبيح وذكر',
      _ => 'أذكار الصباح (تلقائي حسب الوقت)',
    };

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        gradient: bg,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: isDark
              ? AppColors.goldPrimary.withValues(alpha: 0.45)
              : AppColors.emeraldPrimary.withValues(alpha: 0.25),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  title,
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w800,
                    color: titleColor,
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(
                  color: AppColors.goldPrimary.withValues(alpha: 0.22),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  '٣ مرات  ·  التالي ↻',
                  style: TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w700,
                    color: titleColor,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            'سُبْحَانَ اللَّهِ وَبِحَمْدِهِ: عَدَدَ خَلْقِهِ، وَرِضَا نَفْسِهِ، وَزِنَةَ عَرْشِهِ، وَمِدَادَ كَلِمَاتِهِ.',
            style: TextStyle(
              fontFamily: 'Amiri',
              fontSize: 17,
              height: 1.5,
              color: bodyColor,
            ),
          ),
        ],
      ),
    );
  }
}
