import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_colors.dart';
import 'quran_models.dart';
import 'quran_providers.dart';

/// Main Quran Tab (Phase 4): Index across Surahs (114), Juz (30), Hizb (60),
/// Continue Reading banner, FTS5 search entry, Bookmarks, and quick page jump.
class QuranScreen extends ConsumerWidget {
  const QuranScreen({super.key});

  Future<void> _showPageJumpDialog(
    BuildContext context,
    WidgetRef ref,
  ) async {
    final controller = TextEditingController();
    final page = await showDialog<int>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('الانتقال إلى صفحة'),
        content: TextField(
          controller: controller,
          keyboardType: TextInputType.number,
          autofocus: true,
          decoration: const InputDecoration(
            hintText: 'أدخل رقم الصفحة (١ - ٦٠٤)',
            border: OutlineInputBorder(),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('إلغاء'),
          ),
          FilledButton(
            onPressed: () {
              final parsed = int.tryParse(controller.text.trim());
              if (parsed == null || parsed < 1 || parsed > 604) return;
              Navigator.of(ctx).pop(parsed);
            },
            child: const Text('فتح الصفحة'),
          ),
        ],
      ),
    );
    controller.dispose();
    if (page == null || !context.mounted) return;
    context.push('/quran/read?mode=mushaf&sura=1&aya=1&page=$page');
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final surahsAsync = ref.watch(surahListProvider);
    final juzsAsync = ref.watch(juzListProvider);
    final hizbsAsync = ref.watch(hizbListProvider);
    final lastRead = ref.watch(lastReadProvider);
    final bookmarksCount = ref.watch(quranBookmarksProvider).length;
    final theme = Theme.of(context);

    final lastSuraName = surahsAsync.maybeWhen(
      data: (list) => (lastRead.sura >= 1 && lastRead.sura <= list.length)
          ? list[lastRead.sura - 1].name
          : (lastRead.suraName.isNotEmpty ? lastRead.suraName : 'الفاتحة'),
      orElse: () =>
          lastRead.suraName.isNotEmpty ? lastRead.suraName : 'الفاتحة',
    );

    return DefaultTabController(
      length: 3,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('القرآن الكريم'),
          actions: [
            IconButton(
              tooltip: 'مكتبة القراء والتلاوات',
              onPressed: () => context.push('/audio/reciters'),
              icon: const Icon(Icons.headphones_rounded),
            ),
            IconButton(
              tooltip: 'البحث في القرآن',
              onPressed: () => context.push('/quran/search'),
              icon: const Icon(Icons.search_rounded),
            ),
            IconButton(
              tooltip: 'العلامات المرجعية',
              onPressed: () => context.push('/quran/bookmarks'),
              icon: Badge.count(
                count: bookmarksCount,
                isLabelVisible: bookmarksCount > 0,
                child: const Icon(Icons.bookmarks_outlined),
              ),
            ),
          ],
        ),
        body: NestedScrollView(
          headerSliverBuilder: (context, _) {
            return [
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      // Continue Reading Card
                      Card(
                        child: InkWell(
                          borderRadius: BorderRadius.circular(18),
                          onTap: () {
                            context.push(
                              '/quran/read?mode=${lastRead.mode.key}&sura=${lastRead.sura}&aya=${lastRead.aya}&page=${lastRead.page}',
                            );
                          },
                          child: Padding(
                            padding: const EdgeInsets.all(14),
                            child: Row(
                              children: [
                                Container(
                                  width: 48,
                                  height: 48,
                                  decoration: BoxDecoration(
                                    gradient: const LinearGradient(
                                      colors: [
                                        AppColors.emeraldPrimary,
                                        AppColors.emeraldMedium,
                                      ],
                                    ),
                                    borderRadius: BorderRadius.circular(14),
                                  ),
                                  child: const Icon(
                                    Icons.menu_book_rounded,
                                    color: AppColors.goldBright,
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      const Text(
                                        'متابعة القراءة',
                                        style: TextStyle(
                                          fontWeight: FontWeight.w800,
                                          fontSize: 15,
                                        ),
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        'سورة $lastSuraName · آية ${toArabicDigits(lastRead.aya)} · صفحة ${toArabicDigits(lastRead.page)}',
                                        style: TextStyle(
                                          fontSize: 12.5,
                                          color: theme
                                              .colorScheme.onSurfaceVariant,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                FilledButton.tonal(
                                  onPressed: () {
                                    context.push(
                                      '/quran/read?mode=${lastRead.mode.key}&sura=${lastRead.sura}&aya=${lastRead.aya}&page=${lastRead.page}',
                                    );
                                  },
                                  child: const Text('متابعة'),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 10),
                      // Search Entry Bar
                      InkWell(
                        borderRadius: BorderRadius.circular(16),
                        onTap: () => context.push('/quran/search'),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 12,
                          ),
                          decoration: BoxDecoration(
                            color: theme.colorScheme.surfaceContainerLow,
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(
                              color: theme.colorScheme.outlineVariant,
                            ),
                          ),
                          child: Row(
                            children: [
                              Icon(
                                Icons.search_rounded,
                                color: theme.colorScheme.onSurfaceVariant,
                              ),
                              const SizedBox(width: 10),
                              Text(
                                'ابحث عن كلمة أو آية (بدون تشكيل)...',
                                style: TextStyle(
                                  fontSize: 13.5,
                                  color: theme.colorScheme.onSurfaceVariant,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 10),
                      // Quick Shortcuts + Mode Toggle
                      SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: Row(
                          children: [
                            ActionChip(
                              avatar: const Icon(
                                Icons.headphones_rounded,
                                size: 17,
                                color: AppColors.goldPrimary,
                              ),
                              label: const Text(
                                'مكتبة القراء',
                                style: TextStyle(fontWeight: FontWeight.w700),
                              ),
                              onPressed: () => context.push('/audio/reciters'),
                            ),
                            const SizedBox(width: 8),
                            ChoiceChip(
                              label: const Text('عرض المصحف (٦٠٤)'),
                              selected: lastRead.mode == QuranReadingMode.mushaf,
                              onSelected: (_) => unawaited(
                                ref
                                    .read(lastReadProvider.notifier)
                                    .setPreferredMode(QuranReadingMode.mushaf),
                              ),
                            ),
                            const SizedBox(width: 8),
                            ChoiceChip(
                              label: const Text('قائمة الآيات والتفسير'),
                              selected:
                                  lastRead.mode == QuranReadingMode.verseList,
                              onSelected: (_) => unawaited(
                                ref
                                    .read(lastReadProvider.notifier)
                                    .setPreferredMode(
                                      QuranReadingMode.verseList,
                                    ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            ActionChip(
                              avatar: const Icon(
                                Icons.find_in_page_outlined,
                                size: 17,
                              ),
                              label: const Text('الانتقال لصفحة'),
                              onPressed: () =>
                                  unawaited(_showPageJumpDialog(context, ref)),
                            ),
                            const SizedBox(width: 8),
                            ActionChip(
                              avatar: const Icon(
                                Icons.bookmark_outline_rounded,
                                size: 17,
                              ),
                              label: Text(
                                'العلامات (${toArabicDigits(bookmarksCount)})',
                              ),
                              onPressed: () => context.push('/quran/bookmarks'),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              SliverPersistentHeader(
                pinned: true,
                delegate: _SliverTabBarDelegate(
                  TabBar(
                    tabs: const [
                      Tab(text: 'السور (١١٤)'),
                      Tab(text: 'الأجزاء (٣٠)'),
                      Tab(text: 'الأحزاب (٦٠)'),
                    ],
                    labelStyle: const TextStyle(fontWeight: FontWeight.w800),
                    indicatorColor: theme.colorScheme.primary,
                  ),
                  theme.scaffoldBackgroundColor,
                ),
              ),
            ];
          },
          body: TabBarView(
            children: [
              // Tab 1: 114 Surahs
              surahsAsync.when(
                loading: () => const Center(child: CircularProgressIndicator()),
                error: (e, _) => Center(child: Text('تعذّر التحميل: $e')),
                data: (surahs) => ListView.separated(
                  padding: const EdgeInsets.fromLTRB(16, 10, 16, 24),
                  itemCount: surahs.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 8),
                  itemBuilder: (context, idx) {
                    final s = surahs[idx];
                    return _SurahIndexTile(
                      surah: s,
                      preferredMode: lastRead.mode,
                      onOpen: (mode) {
                        context.push(
                          '/quran/read?mode=${mode.key}&sura=${s.idx}&aya=1&page=${s.startPage}',
                        );
                      },
                    );
                  },
                ),
              ),
              // Tab 2: 30 Juz
              juzsAsync.when(
                loading: () => const Center(child: CircularProgressIndicator()),
                error: (e, _) => Center(child: Text('تعذّر التحميل: $e')),
                data: (juzs) => ListView.separated(
                  padding: const EdgeInsets.fromLTRB(16, 10, 16, 24),
                  itemCount: juzs.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 8),
                  itemBuilder: (context, idx) {
                    final j = juzs[idx];
                    return Card(
                      child: ListTile(
                        leading: _NumberBadge(number: j.idx),
                        title: Text(
                          'الجزء ${toArabicDigits(j.idx)}',
                          style: const TextStyle(fontWeight: FontWeight.w800),
                        ),
                        subtitle: Text(
                          'يبدأ من سورة ${j.suraName} · آية ${toArabicDigits(j.aya)}',
                        ),
                        trailing: Text(
                          'ص ${toArabicDigits(j.page)}',
                          style: const TextStyle(
                            fontWeight: FontWeight.w700,
                            color: AppColors.goldPrimary,
                          ),
                        ),
                        onTap: () {
                          context.push(
                            '/quran/read?mode=${lastRead.mode.key}&sura=${j.sura}&aya=${j.aya}&page=${j.page}',
                          );
                        },
                      ),
                    );
                  },
                ),
              ),
              // Tab 3: 60 Hizb
              hizbsAsync.when(
                loading: () => const Center(child: CircularProgressIndicator()),
                error: (e, _) => Center(child: Text('تعذّر التحميل: $e')),
                data: (hizbs) => ListView.separated(
                  padding: const EdgeInsets.fromLTRB(16, 10, 16, 24),
                  itemCount: hizbs.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 8),
                  itemBuilder: (context, idx) {
                    final h = hizbs[idx];
                    return Card(
                      child: ListTile(
                        leading: _NumberBadge(number: h.hizbNumber),
                        title: Text(
                          'الحزب ${toArabicDigits(h.hizbNumber)}',
                          style: const TextStyle(fontWeight: FontWeight.w800),
                        ),
                        subtitle: Text(
                          'الجزء ${toArabicDigits(h.juz)} · سورة ${h.suraName} (${toArabicDigits(h.aya)})',
                        ),
                        trailing: Text(
                          'ص ${toArabicDigits(h.page)}',
                          style: const TextStyle(
                            fontWeight: FontWeight.w700,
                            color: AppColors.goldPrimary,
                          ),
                        ),
                        onTap: () {
                          context.push(
                            '/quran/read?mode=${lastRead.mode.key}&sura=${h.sura}&aya=${h.aya}&page=${h.page}',
                          );
                        },
                      ),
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

class _SurahIndexTile extends StatelessWidget {
  const _SurahIndexTile({
    required this.surah,
    required this.preferredMode,
    required this.onOpen,
  });

  final SurahInfo surah;
  final QuranReadingMode preferredMode;
  final void Function(QuranReadingMode mode) onOpen;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final altMode = preferredMode == QuranReadingMode.mushaf
        ? QuranReadingMode.verseList
        : QuranReadingMode.mushaf;

    return Card(
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: () => onOpen(preferredMode),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          child: Row(
            children: [
              _NumberBadge(number: surah.idx),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'سورة ${surah.name}',
                      style: const TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 15.5,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${surah.revelationLabelAr} · ${toArabicDigits(surah.ayas)} آية · صفحة ${toArabicDigits(surah.startPage)}',
                      style: TextStyle(
                        fontSize: 12,
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              IconButton(
                tooltip: altMode == QuranReadingMode.mushaf
                    ? 'فتح في المصحف'
                    : 'فتح كقائمة آيات',
                onPressed: () => onOpen(altMode),
                icon: Icon(
                  altMode == QuranReadingMode.mushaf
                      ? Icons.menu_book_outlined
                      : Icons.view_agenda_outlined,
                  size: 20,
                  color: theme.colorScheme.primary,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _NumberBadge extends StatelessWidget {
  const _NumberBadge({required this.number});

  final int number;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      width: 40,
      height: 40,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: theme.colorScheme.primaryContainer,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: theme.colorScheme.primary.withValues(alpha: 0.25),
        ),
      ),
      child: Text(
        toArabicDigits(number),
        style: TextStyle(
          fontSize: 13.5,
          fontWeight: FontWeight.w800,
          color: theme.colorScheme.onPrimaryContainer,
        ),
      ),
    );
  }
}

class _SliverTabBarDelegate extends SliverPersistentHeaderDelegate {
  _SliverTabBarDelegate(this.tabBar, this.backgroundColor);

  final TabBar tabBar;
  final Color backgroundColor;

  @override
  double get minExtent => tabBar.preferredSize.height;

  @override
  double get maxExtent => tabBar.preferredSize.height;

  @override
  Widget build(
    BuildContext context,
    double shrinkOffset,
    bool overlapsContent,
  ) {
    return Container(color: backgroundColor, child: tabBar);
  }

  @override
  bool shouldRebuild(_SliverTabBarDelegate oldDelegate) =>
      oldDelegate.backgroundColor != backgroundColor;
}
