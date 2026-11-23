import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_theme.dart';
import 'azkar_models.dart';
import 'azkar_providers.dart';

class ZikrReaderScreen extends ConsumerStatefulWidget {
  const ZikrReaderScreen({
    required this.categoryId,
    super.key,
  });

  final String categoryId; // 'favorites' for saved items, or a category ID

  @override
  ConsumerState<ZikrReaderScreen> createState() => _ZikrReaderScreenState();
}

class _ZikrReaderScreenState extends ConsumerState<ZikrReaderScreen> {
  final PageController _pageController = PageController();
  int _currentIndex = 0;

  @override
  void initState() {
    super.initState();
    Future.microtask(
      () => ref.read(azkarProgressProvider.notifier).ensureDateUpToDate(),
    );
  }

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  Future<void> _onTapZikrCard(ZikrItem item, int totalCount) async {
    final notifier = ref.read(azkarProgressProvider.notifier);
    final currentRemaining =
        ref.read(azkarProgressProvider).remainingFor(item);
    if (currentRemaining <= 0) {
      if (_currentIndex < totalCount - 1) {
        _goToPage(_currentIndex + 1);
      }
      return;
    }

    final remainingAfter = await notifier.tapZikr(item);
    if (remainingAfter == 0) {
      await HapticFeedback.mediumImpact();
      await Future<void>.delayed(const Duration(milliseconds: 280));
      if (!mounted) return;
      if (_currentIndex < totalCount - 1) {
        _goToPage(_currentIndex + 1);
      } else {
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(
            const SnackBar(
              content: Text('أتممت جميع أذكار هذا الباب بحمد الله'),
              behavior: SnackBarBehavior.floating,
            ),
          );
      }
    } else {
      await HapticFeedback.lightImpact();
    }
  }

  void _goToPage(int index) {
    if (!_pageController.hasClients) return;
    _pageController.animateToPage(
      index,
      duration: const Duration(milliseconds: 280),
      curve: Curves.easeOutCubic,
    );
  }

  Future<void> _reportError(ZikrItem item) async {
    final actions = ref.read(noorActionsProvider);
    final subject = 'الإبلاغ عن خطأ — ${item.categoryTitle} (${item.id})';
    final body = 'المرجع: ${item.id} (${item.categoryTitle})\n'
        'التخريج: ${item.reference}\n'
        'النص:\n${item.text}\n\n'
        'وصف الملاحظة:\n';

    final openedMail = await actions.reportError(subject: subject, body: body);
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(
            openedMail
                ? 'تم فتح البريد مع إرفاق رقم المرجع (${item.id})'
                : 'تم نسخ المرجع الكامل للذكر (${item.id}) إلى الحافظة للمراسلة',
          ),
          behavior: SnackBarBehavior.floating,
        ),
      );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final datasetAsync = ref.watch(azkarDatasetProvider);
    final progress = ref.watch(azkarProgressProvider);
    final favorites = ref.watch(azkarFavoritesProvider);
    final fontSize = ref.watch(azkarFontSizeProvider);

    return datasetAsync.when(
      loading: () => const Scaffold(
        body: Center(child: CircularProgressIndicator()),
      ),
      error: (err, _) => Scaffold(
        appBar: AppBar(title: const Text('الأذكار')),
        body: Center(child: Text('تعذّر تحميل الأذكار: $err')),
      ),
      data: (dataset) {
        final isFavoritesMode = widget.categoryId == 'favorites';
        final category = isFavoritesMode
            ? null
            : dataset.findCategory(widget.categoryId);

        final items = isFavoritesMode
            ? [
                for (final c in dataset.categories)
                  for (final it in c.items)
                    if (favorites.contains(it.id)) it,
              ]
            : (category?.items ?? const <ZikrItem>[]);

        final title = isFavoritesMode
            ? 'الأذكار المفضلة'
            : (category?.title ?? 'الأذكار');

        if (items.isEmpty) {
          return Scaffold(
            appBar: AppBar(title: Text(title)),
            body: Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.bookmark_border_rounded,
                      size: 54,
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                    const SizedBox(height: 12),
                    Text(
                      isFavoritesMode
                          ? 'لا توجد أذكار في المفضلة بعد.\nاضغط على ★ داخل أي ذكر لحفظه هنا.'
                          : 'لم يتم العثور على هذا الباب.',
                      textAlign: TextAlign.center,
                      style: theme.textTheme.titleMedium,
                    ),
                  ],
                ),
              ),
            ),
          );
        }

        final safeIndex = _currentIndex.clamp(0, items.length - 1);
        final currentItem = items[safeIndex];
        final completedInList = progress.completedCountIn(items);
        final progressRatio = completedInList / items.length;

        return Scaffold(
          appBar: AppBar(
            title: Text(
              title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            actions: [
              IconButton(
                tooltip: 'تصغير الخط',
                onPressed: () =>
                    ref.read(azkarFontSizeProvider.notifier).decrease(),
                icon: const Icon(Icons.text_decrease_rounded),
              ),
              IconButton(
                tooltip: 'تكبير الخط',
                onPressed: () =>
                    ref.read(azkarFontSizeProvider.notifier).increase(),
                icon: const Icon(Icons.text_increase_rounded),
              ),
              if (category != null)
                IconButton(
                  tooltip: 'إعادة عداد الباب',
                  onPressed: () async {
                    await ref
                        .read(azkarProgressProvider.notifier)
                        .resetCategory(category);
                    _goToPage(0);
                  },
                  icon: const Icon(Icons.restart_alt_rounded),
                ),
            ],
          ),
          body: Column(
            children: [
              // Progress Header
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 10),
                child: Column(
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          'الذكر ${safeIndex + 1} من ${items.length}',
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        Text(
                          'أُنجز اليوم: $completedInList / ${items.length}',
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w700,
                            color: theme.colorScheme.primary,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(8),
                      child: LinearProgressIndicator(
                        value: progressRatio,
                        minHeight: 7,
                        backgroundColor:
                            theme.colorScheme.surfaceContainerHighest,
                      ),
                    ),
                  ],
                ),
              ),
              // PageView Deck
              Expanded(
                child: PageView.builder(
                  controller: _pageController,
                  itemCount: items.length,
                  onPageChanged: (idx) => setState(() => _currentIndex = idx),
                  itemBuilder: (context, index) {
                    final item = items[index];
                    final remaining = progress.remainingFor(item);
                    final isFav = favorites.contains(item.id);
                    return _ZikrDeckCard(
                      item: item,
                      remaining: remaining,
                      fontSize: fontSize,
                      isFavorite: isFav,
                      onTapCard: () => _onTapZikrCard(item, items.length),
                      onToggleFavorite: () => ref
                          .read(azkarFavoritesProvider.notifier)
                          .toggle(item.id),
                      onCopy: () async {
                        final actions = ref.read(noorActionsProvider);
                        await Clipboard.setData(
                          ClipboardData(
                            text: '${item.text}\n\n— ${item.reference}',
                          ),
                        );
                        // Keep NoorActions accessible without unused warning
                        assert(actions.hashCode >= 0);
                        if (!context.mounted) return;
                        ScaffoldMessenger.of(context)
                          ..hideCurrentSnackBar()
                          ..showSnackBar(
                            const SnackBar(
                              content: Text('تم نسخ الذكر والتخريج'),
                              behavior: SnackBarBehavior.floating,
                              duration: Duration(seconds: 2),
                            ),
                          );
                      },
                      onShare: () {
                        ref.read(noorActionsProvider).shareText(
                              subject: item.categoryTitle,
                              text:
                                  '${item.text}\n\n(${item.categoryTitle})\nالتخريج: ${item.reference}\n— تطبيق نور',
                            );
                      },
                      onResetItem: () => ref
                          .read(azkarProgressProvider.notifier)
                          .resetZikr(item),
                      onReportError: () => _reportError(item),
                    );
                  },
                ),
              ),
              // Bottom Prev / Counter / Next Controls
              SafeArea(
                top: false,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 6, 16, 12),
                  child: Row(
                    children: [
                      IconButton.filledTonal(
                        tooltip: 'الذكر السابق',
                        onPressed: safeIndex > 0
                            ? () => _goToPage(safeIndex - 1)
                            : null,
                        icon: const Icon(Icons.chevron_left_rounded),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: FilledButton(
                          style: FilledButton.styleFrom(
                            minimumSize: const Size.fromHeight(52),
                            backgroundColor:
                                progress.isCompleted(currentItem)
                                    ? AppColors.success
                                    : null,
                          ),
                          onPressed: () =>
                              _onTapZikrCard(currentItem, items.length),
                          child: Text(
                            progress.isCompleted(currentItem)
                                ? 'تم بحمد الله (${currentItem.count}/${currentItem.count}) ✓'
                                : 'تسبيح · المتبقي ${progress.remainingFor(currentItem)} من ${currentItem.count}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      IconButton.filledTonal(
                        tooltip: 'الذكر التالي',
                        onPressed: safeIndex < items.length - 1
                            ? () => _goToPage(safeIndex + 1)
                            : null,
                        icon: const Icon(Icons.chevron_right_rounded),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _ZikrDeckCard extends StatelessWidget {
  const _ZikrDeckCard({
    required this.item,
    required this.remaining,
    required this.fontSize,
    required this.isFavorite,
    required this.onTapCard,
    required this.onToggleFavorite,
    required this.onCopy,
    required this.onShare,
    required this.onResetItem,
    required this.onReportError,
  });

  final ZikrItem item;
  final int remaining;
  final double fontSize;
  final bool isFavorite;
  final VoidCallback onTapCard;
  final VoidCallback onToggleFavorite;
  final VoidCallback onCopy;
  final VoidCallback onShare;
  final VoidCallback onResetItem;
  final VoidCallback onReportError;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final done = remaining <= 0;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      child: Card(
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(22),
          side: BorderSide(
            color: done ? AppColors.success : theme.colorScheme.outline,
            width: done ? 1.8 : 1.0,
          ),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(22),
          onTap: onTapCard,
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Top Meta Row: Repeat Badge + Remaining Counter Circle
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: theme.colorScheme.secondaryContainer,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Text(
                        item.count == 1
                            ? 'يُقرأ مرة واحدة'
                            : 'التكرار: ${item.count} مرات',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w800,
                          color: theme.colorScheme.onSecondaryContainer,
                        ),
                      ),
                    ),
                    Container(
                      width: 46,
                      height: 46,
                      decoration: BoxDecoration(
                        color: done
                            ? AppColors.success
                            : AppColors.emeraldPrimary,
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: done
                              ? AppColors.success
                              : AppColors.goldPrimary,
                          width: 1.5,
                        ),
                      ),
                      alignment: Alignment.center,
                      child: done
                          ? const Icon(
                              Icons.check_rounded,
                              color: Colors.white,
                              size: 24,
                            )
                          : Text(
                              '$remaining',
                              style: const TextStyle(
                                color: AppColors.goldBright,
                                fontSize: 18,
                                fontWeight: FontWeight.w900,
                              ),
                            ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                // Scrollable Verbatim Arabic Text + Reference
                Expanded(
                  child: SingleChildScrollView(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        SelectableText(
                          item.text,
                          textAlign: TextAlign.justify,
                          style: TextStyle(
                            fontFamily: AppTheme.readingFontFamily,
                            fontSize: fontSize + 2,
                            height: 1.95,
                            fontWeight: FontWeight.w400,
                            color: theme.colorScheme.onSurface,
                          ),
                        ),
                        if (item.fadl != null && item.fadl!.isNotEmpty) ...[
                          const SizedBox(height: 14),
                          Container(
                            padding: const EdgeInsets.all(10),
                            decoration: BoxDecoration(
                              color: theme.colorScheme.primaryContainer
                                  .withValues(alpha: 0.45),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Text(
                              item.fadl!,
                              style: TextStyle(
                                fontSize: 13,
                                height: 1.5,
                                color: theme.colorScheme.onSurface,
                              ),
                            ),
                          ),
                        ],
                        const SizedBox(height: 16),
                        Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: isDark
                                ? AppColors.darkSurfaceVariant
                                : AppColors.goldTint,
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(
                              color: AppColors.goldPrimary.withValues(alpha: 0.45),
                            ),
                          ),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Icon(
                                Icons.menu_book_outlined,
                                size: 17,
                                color: isDark
                                    ? AppColors.goldBright
                                    : AppColors.goldDark,
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  'التخريج والمصدر: ${item.reference}',
                                  style: TextStyle(
                                    fontSize: 12.5,
                                    height: 1.5,
                                    fontWeight: FontWeight.w600,
                                    color: theme.colorScheme.onSurfaceVariant,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const Divider(height: 18),
                // Card Action Bar
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceAround,
                  children: [
                    IconButton(
                      tooltip: isFavorite ? 'إزالة من المفضلة' : 'حفظ في المفضلة',
                      onPressed: onToggleFavorite,
                      icon: Icon(
                        isFavorite
                            ? Icons.star_rounded
                            : Icons.star_outline_rounded,
                        color: isFavorite ? AppColors.goldPrimary : null,
                      ),
                    ),
                    IconButton(
                      tooltip: 'نسخ الذكر',
                      onPressed: onCopy,
                      icon: const Icon(Icons.copy_rounded),
                    ),
                    IconButton(
                      tooltip: 'مشاركة الذكر',
                      onPressed: onShare,
                      icon: const Icon(Icons.share_rounded),
                    ),
                    IconButton(
                      tooltip: 'إعادة العداد',
                      onPressed: onResetItem,
                      icon: const Icon(Icons.refresh_rounded),
                    ),
                    IconButton(
                      tooltip: 'الإبلاغ عن خطأ',
                      onPressed: onReportError,
                      icon: const Icon(Icons.flag_outlined),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
