import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/platform/noor_actions_client.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/report_error_sheet.dart';
import '../../audio/read_along_controls.dart';
import '../quran_models.dart';
import '../quran_providers.dart';

/// Production 3-Snap Contextual Action & Al-Tafsir Al-Muyassar Bottom Sheet
/// (Architecture Guide §5.1–5.2):
///
/// - **Snap 1 (`0.22` — Compact Action Bar):** Keeps the Mushaf page visible above
///   with zero dark-scrim obfuscation; shows Surah/Ayah/Page citation, Next/Prev
///   Ayah arrows, and quick action chips.
/// - **Snap 2 (`0.58` — Split Tafsir View):** Vocalized Uthmanic Ayah in `Amiri`
///   with full ascender/descender `StrutStyle` & `\u202F` waqf-gluing alongside
///   King Fahd Complex *Al-Tafsir Al-Muyassar*.
/// - **Snap 3 (`0.92` — Full-Screen Reading Mode):** Expanded commentary study.
Future<void> showMushafAyahBottomSheet({
  required BuildContext context,
  required WidgetRef ref,
  required AyahItem initialAyah,
  ValueChanged<AyahItem>? onActiveAyahChanged,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    barrierColor: Colors.black.withValues(alpha: 0.14),
    backgroundColor: Theme.of(context).colorScheme.surface,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (_) => _MushafAyahBottomSheetContent(
      initialAyah: initialAyah,
      onActiveAyahChanged: onActiveAyahChanged,
    ),
  );
}

class _MushafAyahBottomSheetContent extends ConsumerStatefulWidget {
  const _MushafAyahBottomSheetContent({
    required this.initialAyah,
    this.onActiveAyahChanged,
  });

  final AyahItem initialAyah;
  final ValueChanged<AyahItem>? onActiveAyahChanged;

  @override
  ConsumerState<_MushafAyahBottomSheetContent> createState() =>
      _MushafAyahBottomSheetContentState();
}

class _MushafAyahBottomSheetContentState
    extends ConsumerState<_MushafAyahBottomSheetContent> {
  static const List<double> _snapSizes = <double>[0.24, 0.66, 0.92];

  late AyahItem _ayah = widget.initialAyah;
  final DraggableScrollableController _sheetController =
      DraggableScrollableController();
  Future<String>? _tafsirFuture;

  @override
  void initState() {
    super.initState();
    _loadTafsirFor(_ayah);
  }

  @override
  void dispose() {
    _sheetController.dispose();
    super.dispose();
  }

  void _loadTafsirFor(AyahItem target) {
    _tafsirFuture =
        ref.read(quranRepositoryProvider).getTafsir(target.sura, target.aya);
  }

  String get _citation =>
      'سورة ${_ayah.suraName} · الآية ${toArabicDigits(_ayah.aya)}';

  String get _copyableText => '${_ayah.textUthmani}\n[$_citation]';

  bool get _canGoPrevious => !(_ayah.sura == 1 && _ayah.aya == 1);
  bool get _canGoNext => !(_ayah.sura == 114 && _ayah.aya == 6);

  Future<void> _stepAyah(int delta) async {
    final repo = ref.read(quranRepositoryProvider);
    AyahItem? next;

    if (delta > 0) {
      next = await repo.getAyah(_ayah.sura, _ayah.aya + 1);
      if (next == null && _ayah.sura < 114) {
        next = await repo.getAyah(_ayah.sura + 1, 1);
      }
    } else if (delta < 0) {
      if (_ayah.aya > 1) {
        next = await repo.getAyah(_ayah.sura, _ayah.aya - 1);
      } else if (_ayah.sura > 1) {
        final surahs = await repo.getSurahs();
        final prevSurah = surahs[_ayah.sura - 2];
        next = await repo.getAyah(prevSurah.idx, prevSurah.ayas);
      }
    }

    if (next == null || !mounted) return;
    HapticFeedback.selectionClick();
    setState(() {
      _ayah = next!;
      _loadTafsirFor(_ayah);
    });
    widget.onActiveAyahChanged?.call(next);
  }

  void _snapToTafsirSplit() {
    if (!_sheetController.isAttached) return;
    final target = _sheetController.size < 0.50 ? _snapSizes[1] : _snapSizes[2];
    _sheetController.animateTo(
      target,
      duration: const Duration(milliseconds: 240),
      curve: Curves.easeOutCubic,
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final bookmarks = ref.watch(quranBookmarksProvider);
    final isBookmarked = bookmarks.any((b) => b.id == _ayah.key);

    return DraggableScrollableSheet(
      controller: _sheetController,
      expand: false,
      snap: true,
      snapSizes: _snapSizes,
      initialChildSize: _snapSizes[1],
      minChildSize: 0.20,
      maxChildSize: _snapSizes[2],
      builder: (context, scrollController) {
        return SingleChildScrollView(
          controller: scrollController,
          padding: const EdgeInsets.fromLTRB(18, 2, 18, 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
            // Header row: Citation badge + Page/Juz + Previous/Next Ayah navigation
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
                Expanded(
                  child: Text(
                    'صفحة ${toArabicDigits(_ayah.page)} · الجزء ${toArabicDigits(_ayah.juz)}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 11.5,
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
                IconButton(
                  tooltip: 'الآية السابقة',
                  visualDensity: VisualDensity.compact,
                  onPressed: _canGoPrevious ? () => _stepAyah(-1) : null,
                  icon: const Icon(Icons.chevron_right_rounded, size: 22),
                ),
                IconButton(
                  tooltip: 'الآية التالية',
                  visualDensity: VisualDensity.compact,
                  onPressed: _canGoNext ? () => _stepAyah(1) : null,
                  icon: const Icon(Icons.chevron_left_rounded, size: 22),
                ),
              ],
            ),
            const SizedBox(height: 10),

            // Snap 1 Quick Action Chips (immediately visible even in compact 24% peek!)
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                _MushafSheetActionChip(
                  icon: Icons.play_circle_outline_rounded,
                  label: 'تلاوة من هنا',
                  onTap: () async {
                    final target = _ayah;
                    Navigator.of(context).pop();
                    await startAyahReadAlong(
                      context: context,
                      ref: ref,
                      sura: target.sura,
                      aya: target.aya,
                      pageNumber: target.page,
                    );
                  },
                ),
                _MushafSheetActionChip(
                  icon: isBookmarked
                      ? Icons.bookmark_rounded
                      : Icons.bookmark_border_rounded,
                  label: isBookmarked ? 'محفوظة' : 'علامة مرجعية',
                  active: isBookmarked,
                  onTap: () async {
                    final added = await ref
                        .read(quranBookmarksProvider.notifier)
                        .toggleBookmark(
                          sura: _ayah.sura,
                          aya: _ayah.aya,
                          page: _ayah.page,
                          suraName: _ayah.suraName,
                          excerpt: _ayah.bodyWithoutLeadingBasmala,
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
                _MushafSheetActionChip(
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
                _MushafSheetActionChip(
                  icon: Icons.share_outlined,
                  label: 'مشاركة',
                  onTap: () async {
                    await const NoorActionsClient().shareText(
                      subject: _citation,
                      text: _copyableText,
                    );
                  },
                ),
                _MushafSheetActionChip(
                  icon: Icons.open_in_full_rounded,
                  label: 'توسيع التفسير',
                  onTap: _snapToTafsirSplit,
                ),
                _MushafSheetActionChip(
                  icon: Icons.flag_outlined,
                  label: 'الإبلاغ عن خطأ',
                  onTap: () async {
                    await showReportErrorSheet(
                      context: context,
                      subject: 'بلاغ نص قرآني — $_citation',
                      body:
                          'المرجع: $_citation (صفحة ${_ayah.page})\nالنص:\n${_ayah.textUthmani}\n\nوصف الملاحظة:\n',
                    );
                  },
                ),
              ],
            ),
            const SizedBox(height: 14),

            // Snap 2: Vocalized Uthmanic Ayah Card (KFGQPC UthmanicHafs + StrutStyle + U+00A0 waqf glue)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
              decoration: BoxDecoration(
                color: theme.colorScheme.surfaceContainerLow,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: theme.colorScheme.outlineVariant),
              ),
              child: SelectableText(
                formatQuranTextForDisplay(_ayah.textUthmani),
                textDirection: TextDirection.rtl,
                textAlign: TextAlign.start,
                strutStyle: const StrutStyle(
                  fontFamily: 'UthmanicHafs',
                  fontSize: 25,
                  height: 2.2,
                  forceStrutHeight: true,
                ),
                textHeightBehavior: const TextHeightBehavior(
                  applyHeightToFirstAscent: true,
                  applyHeightToLastDescent: true,
                  leadingDistribution: TextLeadingDistribution.even,
                ),
                style: TextStyle(
                  fontFamily: 'UthmanicHafs',
                  fontSize: 25,
                  height: 2.2,
                  color: theme.colorScheme.onSurface,
                ),
              ),
            ),
            const SizedBox(height: 16),

            // Commentary Header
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

            // Snap 2 / Snap 3: Commentary Body
            FutureBuilder<String>(
              future: _tafsirFuture,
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
                      height: 1.85,
                      color: theme.colorScheme.onSurface,
                    ),
                  ),
                );
              },
            ),
          ],
          ),
        );
      },
    );
  }
}

class _MushafSheetActionChip extends StatelessWidget {
  const _MushafSheetActionChip({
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
        color:
            active ? AppColors.goldPrimary : theme.colorScheme.outlineVariant,
      ),
      backgroundColor: active
          ? AppColors.goldPrimary.withValues(alpha: 0.12)
          : theme.colorScheme.surfaceContainerLow,
      onPressed: onTap,
    );
  }
}
