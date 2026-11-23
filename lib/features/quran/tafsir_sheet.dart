import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/platform/noor_actions_client.dart';
import '../../core/theme/app_colors.dart';
import '../audio/read_along_controls.dart';
import 'quran_models.dart';
import 'quran_providers.dart';

/// Opens the interactive Ayah Action & Al-Tafsir al-Muyassar bottom sheet
/// shared across both 604-page Mushaf and Verse-list reading modes.
Future<void> showAyahTafsirSheet({
  required BuildContext context,
  required WidgetRef ref,
  required AyahItem ayah,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    backgroundColor: Theme.of(context).colorScheme.surface,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (_) => _AyahTafsirSheetContent(ayah: ayah),
  );
}

class _AyahTafsirSheetContent extends ConsumerWidget {
  const _AyahTafsirSheetContent({required this.ayah});

  final AyahItem ayah;

  String get _citation =>
      'سورة ${ayah.suraName} · الآية ${toArabicDigits(ayah.aya)}';

  String get _copyableText => '${ayah.textUthmani}\n[$_citation]';

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final bookmarks = ref.watch(quranBookmarksProvider);
    final isBookmarked = bookmarks.any((b) => b.id == ayah.key);
    final repo = ref.read(quranRepositoryProvider);

    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.64,
      minChildSize: 0.42,
      maxChildSize: 0.92,
      builder: (context, scrollController) {
        return ListView(
          controller: scrollController,
          padding: const EdgeInsets.fromLTRB(18, 4, 18, 24),
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 5,
                  ),
                  decoration: BoxDecoration(
                    color: theme.colorScheme.primaryContainer,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    _citation,
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: theme.colorScheme.onPrimaryContainer,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  'صفحة ${toArabicDigits(ayah.page)} · الجزء ${toArabicDigits(ayah.juz)}',
                  style: TextStyle(
                    fontSize: 12,
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: theme.colorScheme.surfaceContainerLow,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: theme.colorScheme.outlineVariant),
              ),
              child: SelectableText(
                ayah.textUthmani,
                textDirection: TextDirection.rtl,
                textAlign: TextAlign.justify,
                style: TextStyle(
                  fontFamily: 'Amiri',
                  fontSize: 23,
                  height: 1.85,
                  color: theme.colorScheme.onSurface,
                ),
              ),
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                _SheetActionChip(
                  icon: isBookmarked
                      ? Icons.bookmark_rounded
                      : Icons.bookmark_border_rounded,
                  label: isBookmarked ? 'محفوظة' : 'علامة مرجعية',
                  active: isBookmarked,
                  onTap: () async {
                    final added = await ref
                        .read(quranBookmarksProvider.notifier)
                        .toggleBookmark(
                          sura: ayah.sura,
                          aya: ayah.aya,
                          page: ayah.page,
                          suraName: ayah.suraName,
                          excerpt: ayah.bodyWithoutLeadingBasmala,
                        );
                    if (!context.mounted) return;
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text(
                          added
                              ? 'تمت إضافة الآية إلى العلامات المرجعية'
                              : 'تمت إزالة العلامة المرجعية',
                        ),
                      ),
                    );
                  },
                ),
                _SheetActionChip(
                  icon: Icons.play_circle_outline_rounded,
                  label: 'تلاوة من هنا',
                  onTap: () async {
                    Navigator.of(context).pop();
                    await startAyahReadAlong(
                      context: context,
                      ref: ref,
                      sura: ayah.sura,
                      aya: ayah.aya,
                      pageNumber: ayah.page,
                    );
                  },
                ),
                _SheetActionChip(
                  icon: Icons.copy_rounded,
                  label: 'نسخ',
                  onTap: () async {
                    await Clipboard.setData(ClipboardData(text: _copyableText));
                    if (!context.mounted) return;
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('تم نسخ الآية الكريمة')),
                    );
                  },
                ),
                _SheetActionChip(
                  icon: Icons.share_outlined,
                  label: 'مشاركة',
                  onTap: () async {
                    await const NoorActionsClient().shareText(
                      subject: _citation,
                      text: _copyableText,
                    );
                  },
                ),
                _SheetActionChip(
                  icon: Icons.flag_outlined,
                  label: 'الإبلاغ عن خطأ',
                  onTap: () async {
                    final opened = await const NoorActionsClient().reportError(
                      subject: 'بلاغ نص قرآني — $_citation',
                      body:
                          'المرجع: $_citation (صفحة ${ayah.page})\nالنص:\n${ayah.textUthmani}\n\nوصف الملاحظة:\n',
                    );
                    if (!context.mounted) return;
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text(
                          opened
                              ? 'تم فتح البريد لإرسال الملاحظة'
                              : 'تم نسخ بيانات الآية للحافظة لإرسالها',
                        ),
                      ),
                    );
                  },
                ),
              ],
            ),
            const SizedBox(height: 18),
            Row(
              children: [
                Icon(
                  Icons.menu_book_rounded,
                  size: 18,
                  color: theme.colorScheme.primary,
                ),
                const SizedBox(width: 8),
                Text(
                  'التفسير الميسر',
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const Spacer(),
                Text(
                  'مجمع الملك فهد',
                  style: TextStyle(
                    fontSize: 11.5,
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            FutureBuilder<String>(
              future: repo.getTafsir(ayah.sura, ayah.aya),
              builder: (context, snapshot) {
                if (snapshot.connectionState == ConnectionState.waiting) {
                  return const Padding(
                    padding: EdgeInsets.symmetric(vertical: 20),
                    child: Center(child: CircularProgressIndicator()),
                  );
                }
                final text = snapshot.data ?? '';
                if (text.isEmpty) {
                  return const Text('لم يتم العثور على التفسير لهذه الآية.');
                }
                return Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: theme.colorScheme.surfaceContainerLowest,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: theme.colorScheme.outlineVariant),
                  ),
                  child: SelectableText(
                    text,
                    textDirection: TextDirection.rtl,
                    style: TextStyle(
                      fontSize: 16.5,
                      height: 1.8,
                      color: theme.colorScheme.onSurface,
                    ),
                  ),
                );
              },
            ),
          ],
        );
      },
    );
  }
}

class _SheetActionChip extends StatelessWidget {
  const _SheetActionChip({
    required this.icon,
    required this.label,
    required this.onTap,
    this.active = false,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool active;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ActionChip(
      avatar: Icon(
        icon,
        size: 17,
        color: active ? AppColors.goldPrimary : theme.colorScheme.primary,
      ),
      label: Text(
        label,
        style: TextStyle(
          fontSize: 12.5,
          fontWeight: active ? FontWeight.w700 : FontWeight.w600,
        ),
      ),
      side: BorderSide(
        color: active ? AppColors.goldPrimary : theme.colorScheme.outlineVariant,
      ),
      backgroundColor: active
          ? AppColors.goldPrimary.withValues(alpha: 0.12)
          : theme.colorScheme.surfaceContainerLow,
      onPressed: onTap,
    );
  }
}
