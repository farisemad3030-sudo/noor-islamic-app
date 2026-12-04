import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_colors.dart';
import 'quran_models.dart';
import 'quran_providers.dart';

/// Displays saved Quran ayah/page bookmarks with instant jump & removal.
class QuranBookmarksScreen extends ConsumerWidget {
  const QuranBookmarksScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final bookmarks = ref.watch(quranBookmarksProvider);
    final preferredMode = ref.watch(lastReadProvider).mode;
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(
        title: Text(
          'العلامات المرجعية (${toArabicDigits(bookmarks.length)})',
        ),
      ),
      body: bookmarks.isEmpty
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.bookmark_border_rounded,
                      size: 56,
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                    const SizedBox(height: 12),
                    Text(
                      'لا توجد علامات مرجعية بعد',
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'اضغط على أي آية أثناء القراءة لحفظها والعودة إليها لاحقاً.',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
            )
          : ListView.separated(
              padding: const EdgeInsets.all(16),
              itemCount: bookmarks.length,
              separatorBuilder: (_, _) => const SizedBox(height: 10),
              itemBuilder: (context, index) {
                final b = bookmarks[index];
                return Card(
                  child: InkWell(
                    borderRadius: BorderRadius.circular(18),
                    onTap: () {
                      context.push(
                        '/quran/read?mode=${preferredMode.key}&sura=${b.sura}&aya=${b.aya}&page=${b.page}',
                      );
                    },
                    child: Padding(
                      padding: const EdgeInsets.all(14),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Row(
                            children: [
                              const Icon(
                                Icons.bookmark_rounded,
                                size: 19,
                                color: AppColors.goldPrimary,
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  'سورة ${b.suraName} · آية ${toArabicDigits(b.aya)} (ص ${toArabicDigits(b.page)})',
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w800,
                                    fontSize: 13.5,
                                  ),
                                ),
                              ),
                              IconButton(
                                tooltip: 'حذف العلامة',
                                onPressed: () => unawaited(
                                  ref
                                      .read(quranBookmarksProvider.notifier)
                                      .removeBookmark(b.id),
                                ),
                                icon: const Icon(
                                  Icons.delete_outline_rounded,
                                  size: 20,
                                ),
                              ),
                            ],
                          ),
                          if (b.excerpt.isNotEmpty) ...[
                            const SizedBox(height: 6),
                            Text(
                              formatQuranTextForDisplay(b.excerpt),
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              textDirection: TextDirection.rtl,
                              strutStyle: const StrutStyle(
                                fontFamily: 'UthmanicHafs',
                                fontSize: 21,
                                height: 2.05,
                                forceStrutHeight: true,
                              ),
                              style: TextStyle(
                                fontFamily: 'UthmanicHafs',
                                fontSize: 21,
                                height: 2.05,
                                color: theme.colorScheme.onSurface,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                );
              },
            ),
    );
  }
}
