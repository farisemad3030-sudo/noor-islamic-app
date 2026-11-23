import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/l10n/app_strings.dart';
import '../../core/router.dart';
import '../../core/storage/theme_provider.dart';

class MoreScreen extends ConsumerWidget {
  const MoreScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final themeMode = ref.watch(themeModeProvider);

    return Scaffold(
      appBar: AppBar(title: const Text(AppStrings.moreTitle)),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
        children: [
          Text(
            AppStrings.appearanceSection,
            style: theme.textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w800,
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 8),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: SegmentedButton<ThemeMode>(
                segments: const [
                  ButtonSegment(
                    value: ThemeMode.light,
                    icon: Icon(Icons.light_mode_rounded),
                    label: Text(AppStrings.themeLight),
                  ),
                  ButtonSegment(
                    value: ThemeMode.dark,
                    icon: Icon(Icons.dark_mode_rounded),
                    label: Text(AppStrings.themeDark),
                  ),
                  ButtonSegment(
                    value: ThemeMode.system,
                    icon: Icon(Icons.settings_brightness_rounded),
                    label: Text(AppStrings.themeSystem),
                  ),
                ],
                selected: {themeMode},
                onSelectionChanged: (selection) {
                  ref
                      .read(themeModeProvider.notifier)
                      .setThemeMode(selection.first);
                },
              ),
            ),
          ),
          const SizedBox(height: 18),
          Text(
            AppStrings.settingsSection,
            style: theme.textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w800,
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 8),
          Card(
            child: Column(
              children: [
                _MoreTile(
                  icon: Icons.schedule_rounded,
                  title: 'جدول المواقيت والتقويم الهجري',
                  subtitle: 'مواقيت الشهر والتعديل الهجري',
                  onTap: () => context.push(AppRoutes.prayerTimes),
                ),
                const Divider(height: 1),
                _MoreTile(
                  icon: Icons.tune_rounded,
                  title: AppStrings.prayerSettingsTitle,
                  subtitle: 'المدينة، طريقة الحساب، أصوات الأذان والإقامة',
                  onTap: () => context.push(AppRoutes.prayerSettings),
                ),
                const Divider(height: 1),
                _MoreTile(
                  icon: Icons.alarm_on_rounded,
                  title: AppStrings.remindersSettingsTitle,
                  subtitle: 'أذكار الصباح والمساء والنوم والصلاة على النبي ﷺ',
                  onTap: () => context.push(AppRoutes.remindersSettings),
                ),
                const Divider(height: 1),
                _MoreTile(
                  icon: Icons.widgets_rounded,
                  title: 'ودجت الشاشة الرئيسية',
                  subtitle: 'عداد الصلاة القادمة والأذكار اليومية خارج التطبيق',
                  onTap: () => context.push(AppRoutes.widgetsSettings),
                ),
                const Divider(height: 1),
                _MoreTile(
                  icon: Icons.notifications_active_outlined,
                  title: AppStrings.reminderCheckTitle,
                  subtitle: 'فحص أذونات الأذان والبطارية والتشغيل التلقائي',
                  onTap: () => context.push(AppRoutes.reminderCheck),
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),
          Text(
            AppStrings.toolsSection,
            style: theme.textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w800,
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 8),
          Card(
            child: Column(
              children: [
                _MoreTile(
                  icon: Icons.explore_rounded,
                  title: AppStrings.featureQibla,
                  subtitle: 'بوصلة القبلة والمسافة إلى الكعبة المشرفة',
                  onTap: () => context.push(AppRoutes.qibla),
                ),
                const Divider(height: 1),
                _MoreTile(
                  icon: Icons.touch_app_rounded,
                  title: AppStrings.featureTasbeeh,
                  subtitle: 'سبحة إلكترونية بالأهداف والسجل اليومي',
                  onTap: () => context.push(AppRoutes.tasbeeh),
                ),
                const Divider(height: 1),
                _MoreTile(
                  icon: Icons.star_outline_rounded,
                  title: AppStrings.featureNames,
                  subtitle: '٩٩ اسماً بالمعاني والأدلة من الكتاب والسنة',
                  onTap: () => context.push(AppRoutes.namesOfAllah),
                ),
                const Divider(height: 1),
                _MoreTile(
                  icon: Icons.check_circle_outline_rounded,
                  title: AppStrings.featureTracker,
                  subtitle: 'سجل صلواتك الأسبوعي والشهري وسلسلة الالتزام',
                  onTap: () => context.push(AppRoutes.prayerTracker),
                ),
                const Divider(height: 1),
                _MoreTile(
                  icon: Icons.verified_outlined,
                  title: AppStrings.sourcesPageTitle,
                  subtitle: 'المصادر الشرعية، التراخيص، وميثاق الخصوصية',
                  onTap: () => context.push(AppRoutes.sources),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _MoreTile extends StatelessWidget {
  const _MoreTile({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ListTile(
      minTileHeight: 62,
      leading: Container(
        width: 40,
        height: 40,
        decoration: BoxDecoration(
          color: theme.colorScheme.primaryContainer,
          borderRadius: BorderRadius.circular(11),
        ),
        child: Icon(
          icon,
          size: 21,
          color: theme.colorScheme.onPrimaryContainer,
        ),
      ),
      title: Text(
        title,
        style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w700),
      ),
      subtitle: Text(
        subtitle,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          fontSize: 12,
          color: theme.colorScheme.onSurfaceVariant,
        ),
      ),
      trailing: Icon(
        Icons.chevron_right_rounded,
        color: theme.colorScheme.onSurfaceVariant,
      ),
      onTap: onTap,
    );
  }
}
