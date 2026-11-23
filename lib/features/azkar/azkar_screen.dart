import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/l10n/app_strings.dart';
import '../../core/theme/app_colors.dart';
import 'azkar_models.dart';
import 'azkar_providers.dart';

class AzkarScreen extends ConsumerStatefulWidget {
  const AzkarScreen({super.key});

  @override
  ConsumerState<AzkarScreen> createState() => _AzkarScreenState();
}

class _AzkarScreenState extends ConsumerState<AzkarScreen> {
  final TextEditingController _searchCtrl = TextEditingController();
  String _query = '';

  @override
  void initState() {
    super.initState();
    Future.microtask(
      () => ref.read(azkarProgressProvider.notifier).ensureDateUpToDate(),
    );
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final datasetAsync = ref.watch(azkarDatasetProvider);
    final progress = ref.watch(azkarProgressProvider);
    final favorites = ref.watch(azkarFavoritesProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text(AppStrings.azkarTitle),
        actions: [
          IconButton(
            tooltip: 'الأذكار المفضلة',
            onPressed: () => context.push('/azkar/favorites'),
            icon: Badge(
              isLabelVisible: favorites.isNotEmpty,
              label: Text('${favorites.length}'),
              child: const Icon(Icons.star_rounded),
            ),
          ),
        ],
      ),
      body: datasetAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (err, _) => Center(child: Text('تعذّر تحميل الأذكار: $err')),
        data: (dataset) {
          final normQuery = normalizeArabicForSearch(_query);
          final featured = dataset.featuredCategories;

          final matchingCategories = normQuery.isEmpty
              ? dataset.categories
              : dataset.categories
                  .where((c) => c.searchTitle.contains(normQuery))
                  .toList();

          final matchingItems =
              normQuery.isEmpty ? const <ZikrItem>[] : dataset.searchItems(_query);

          final totalCompletedToday = dataset.categories.fold<int>(
            0,
            (sum, c) => sum + progress.completedCountIn(c.items),
          );

          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 6, 16, 24),
            children: [
              // Search Bar
              TextField(
                controller: _searchCtrl,
                decoration: InputDecoration(
                  hintText: 'ابحث في ١٣٣ باباً و٣٠٢ ذكر من حصن المسلم...',
                  prefixIcon: const Icon(Icons.search_rounded),
                  suffixIcon: _query.isNotEmpty
                      ? IconButton(
                          tooltip: 'مسح البحث',
                          onPressed: () {
                            _searchCtrl.clear();
                            setState(() => _query = '');
                          },
                          icon: const Icon(Icons.close_rounded),
                        )
                      : null,
                  filled: true,
                  fillColor: theme.colorScheme.surface,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(16),
                    borderSide: BorderSide(color: theme.colorScheme.outline),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(16),
                    borderSide: BorderSide(color: theme.colorScheme.outline),
                  ),
                ),
                onChanged: (v) => setState(() => _query = v),
              ),
              const SizedBox(height: 14),

              if (normQuery.isEmpty) ...[
                // Daily Summary Banner
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      colors: [AppColors.emeraldDeep, AppColors.emeraldPrimary],
                    ),
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(
                      color: AppColors.goldPrimary.withValues(alpha: 0.7),
                    ),
                  ),
                  child: Row(
                    children: [
                      const Icon(
                        Icons.verified_rounded,
                        color: AppColors.goldBright,
                        size: 28,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'حصن المسلم — موثّق بالتخريج',
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 14.5,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            Text(
                              'أنجزت اليوم $totalCompletedToday من أصل ${dataset.totalItems} ذكر · يتجدد العداد يومياً',
                              style: const TextStyle(
                                color: Color(0xFFD6EDE4),
                                fontSize: 12,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),

                // Featured Daily Categories Grid
                Text(
                  'الأذكار اليومية الأساسية',
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 10),
                GridView.builder(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  itemCount: featured.length,
                  gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: 2,
                    mainAxisSpacing: 10,
                    crossAxisSpacing: 10,
                    childAspectRatio: 1.68,
                  ),
                  itemBuilder: (context, index) {
                    final cat = featured[index];
                    final done = progress.completedCountIn(cat.items);
                    return _FeaturedCategoryCard(
                      category: cat,
                      doneCount: done,
                      onTap: () => context.push('/azkar/category/${cat.id}'),
                    );
                  },
                ),
                const SizedBox(height: 18),
              ],

              if (normQuery.isNotEmpty && matchingItems.isNotEmpty) ...[
                Text(
                  'نتائج في نصوص الأذكار (${matchingItems.length})',
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w800,
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 8),
                for (final item in matchingItems.take(20)) ...[
                  Card(
                    child: ListTile(
                      title: Text(
                        item.text,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      subtitle: Text(
                        '${item.categoryTitle} · ${item.reference}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 11.5),
                      ),
                      trailing: const Icon(Icons.chevron_right_rounded),
                      onTap: () =>
                          context.push('/azkar/category/${item.categoryId}'),
                    ),
                  ),
                  const SizedBox(height: 8),
                ],
                const SizedBox(height: 10),
              ],

              Text(
                normQuery.isEmpty
                    ? 'جميع أبواب حصن المسلم (${dataset.categories.length})'
                    : 'الأبواب المطابقة (${matchingCategories.length})',
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 8),
              for (final cat in matchingCategories) ...[
                _CategoryRowCard(
                  category: cat,
                  doneCount: progress.completedCountIn(cat.items),
                  onTap: () => context.push('/azkar/category/${cat.id}'),
                ),
                const SizedBox(height: 8),
              ],
            ],
          );
        },
      ),
    );
  }
}

class _FeaturedCategoryCard extends StatelessWidget {
  const _FeaturedCategoryCard({
    required this.category,
    required this.doneCount,
    required this.onTap,
  });

  final AzkarCategory category;
  final int doneCount;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final total = category.items.length;
    final complete = doneCount >= total;

    return Card(
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Icon(
                    complete
                        ? Icons.check_circle_rounded
                        : Icons.auto_awesome_rounded,
                    size: 20,
                    color: complete
                        ? AppColors.success
                        : theme.colorScheme.primary,
                  ),
                  Text(
                    '$doneCount / $total',
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w800,
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
              Text(
                category.title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w800,
                  height: 1.3,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CategoryRowCard extends StatelessWidget {
  const _CategoryRowCard({
    required this.category,
    required this.doneCount,
    required this.onTap,
  });

  final AzkarCategory category;
  final int doneCount;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final total = category.items.length;
    final complete = doneCount >= total;

    return Card(
      child: ListTile(
        minTileHeight: 58,
        onTap: onTap,
        leading: Container(
          width: 38,
          height: 38,
          decoration: BoxDecoration(
            color: complete
                ? AppColors.success.withValues(alpha: 0.16)
                : theme.colorScheme.primaryContainer,
            borderRadius: BorderRadius.circular(10),
          ),
          alignment: Alignment.center,
          child: Text(
            '${category.chapterNumber}',
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w800,
              color: complete
                  ? AppColors.success
                  : theme.colorScheme.onPrimaryContainer,
            ),
          ),
        ),
        title: Text(
          category.title,
          style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
        ),
        subtitle: Text(
          '$total ذكر · المنجز: $doneCount',
          style: TextStyle(
            fontSize: 12,
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
        trailing: const Icon(Icons.chevron_right_rounded),
      ),
    );
  }
}
