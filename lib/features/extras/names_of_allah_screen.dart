import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/platform/noor_actions_client.dart';
import '../../core/theme/app_colors.dart';
import 'extras_models.dart';
import 'extras_providers.dart';

class NamesOfAllahScreen extends ConsumerStatefulWidget {
  const NamesOfAllahScreen({super.key});

  @override
  ConsumerState<NamesOfAllahScreen> createState() => _NamesOfAllahScreenState();
}

class _NamesOfAllahScreenState extends ConsumerState<NamesOfAllahScreen> {
  final _searchCtrl = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final asyncDataset = ref.watch(namesOfAllahProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('أسماء الله الحسنى'),
      ),
      body: asyncDataset.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (err, _) => Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Text('تعذّر تحميل أسماء الله الحسنى: $err'),
          ),
        ),
        data: (dataset) {
          final normQuery = normalizeExtrasArabic(_query);
          final filtered = normQuery.isEmpty
              ? dataset.names
              : dataset.names
                  .where((n) => n.searchText.contains(normQuery))
                  .toList(growable: false);

          return Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
                child: TextField(
                  controller: _searchCtrl,
                  onChanged: (v) => setState(() => _query = v),
                  decoration: InputDecoration(
                    hintText: 'ابحث في الأسماء الحسنى أو معانيها...',
                    prefixIcon: const Icon(Icons.search_rounded),
                    suffixIcon: _query.isNotEmpty
                        ? IconButton(
                            icon: const Icon(Icons.clear_rounded),
                            onPressed: () {
                              _searchCtrl.clear();
                              setState(() => _query = '');
                            },
                          )
                        : null,
                    filled: true,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                      borderSide: BorderSide.none,
                    ),
                    contentPadding: const EdgeInsets.symmetric(vertical: 10),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 2),
                child: Row(
                  children: [
                    Text(
                      'المعروض: ${toArabicDigitsExtras(filtered.length)} من ${toArabicDigitsExtras(dataset.names.length)} اسماً',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                    const Spacer(),
                    Text(
                      'د. سعيد بن علي القحطاني',
                      style: TextStyle(
                        fontSize: 11.5,
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 4),
              Expanded(
                child: filtered.isEmpty
                    ? Center(
                        child: Text(
                          'لا توجد نتائج مطابقة لـ «$_query»',
                          style: theme.textTheme.bodyMedium,
                        ),
                      )
                    : GridView.builder(
                        padding: const EdgeInsets.fromLTRB(16, 6, 16, 24),
                        itemCount: filtered.length,
                        gridDelegate:
                            const SliverGridDelegateWithFixedCrossAxisCount(
                          crossAxisCount: 2,
                          mainAxisSpacing: 10,
                          crossAxisSpacing: 10,
                          childAspectRatio: 1.05,
                        ),
                        itemBuilder: (context, index) {
                          final item = filtered[index];
                          return _NameCard(
                            item: item,
                            onTap: () => _openDetailSheet(context, item),
                          );
                        },
                      ),
              ),
            ],
          );
        },
      ),
    );
  }

  void _openDetailSheet(BuildContext context, NameOfAllah item) {
    final theme = Theme.of(context);
    const actionsClient = NoorActionsClient();
    final sharePayload = StringBuffer()
      ..writeln('${item.nameArabic} — من أسماء الله الحسنى')
      ..writeln('المعنى: ${item.meaning}');
    if (item.quranEvidence.isNotEmpty) {
      final q = item.quranEvidence.first;
      sharePayload.writeln('قال تعالى: ﴿${q.text}﴾ ${q.source}');
    }
    sharePayload.writeln('— تطبيق نور الإسلامي');

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (ctx) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.72,
        maxChildSize: 0.92,
        minChildSize: 0.45,
        builder: (context, scrollController) => ListView(
          controller: scrollController,
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 28),
          children: [
            // Calligraphic header
            Container(
              padding: const EdgeInsets.symmetric(vertical: 18, horizontal: 16),
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  colors: [AppColors.emeraldPrimary, AppColors.emeraldDeep],
                ),
                borderRadius: BorderRadius.circular(18),
                border: Border.all(
                  color: AppColors.goldPrimary.withValues(alpha: 0.65),
                ),
              ),
              child: Column(
                children: [
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                    decoration: BoxDecoration(
                      color: AppColors.goldPrimary.withValues(alpha: 0.2),
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Text(
                      'الاسم ${toArabicDigitsExtras(item.id)} من ٩٩',
                      style: const TextStyle(
                        color: AppColors.goldBright,
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    item.nameArabic,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontFamily: 'Amiri',
                      fontSize: 38,
                      fontWeight: FontWeight.w700,
                      color: Colors.white,
                      height: 1.3,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    item.meaning,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontSize: 14,
                      color: Colors.white70,
                      height: 1.5,
                    ),
                  ),
                ],
              ),
            ),

            const SizedBox(height: 12),

            // Copy & Share row
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () async {
                      await Clipboard.setData(
                        ClipboardData(text: sharePayload.toString()),
                      );
                      if (ctx.mounted) {
                        ScaffoldMessenger.of(ctx).showSnackBar(
                          const SnackBar(content: Text('تم نسخ الاسم ومعناه')),
                        );
                      }
                    },
                    icon: const Icon(Icons.copy_rounded, size: 18),
                    label: const Text('نسخ'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: FilledButton.tonalIcon(
                    onPressed: () => actionsClient.shareText(
                      subject: 'أسماء الله الحسنى: ${item.nameArabic}',
                      text: sharePayload.toString(),
                    ),
                    icon: const Icon(Icons.share_rounded, size: 18),
                    label: const Text('مشاركة'),
                  ),
                ),
              ],
            ),

            if (item.quranEvidence.isNotEmpty) ...[
              const SizedBox(height: 16),
              _SectionTitle(title: 'الدليل من القرآن الكريم', theme: theme),
              const SizedBox(height: 6),
              for (final ev in item.quranEvidence.take(3))
                Card(
                  margin: const EdgeInsets.only(bottom: 8),
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(
                          '﴿${ev.text}﴾',
                          style: const TextStyle(
                            fontFamily: 'Amiri',
                            fontSize: 19,
                            height: 1.7,
                          ),
                        ),
                        if (ev.source.isNotEmpty) ...[
                          const SizedBox(height: 4),
                          Text(
                            ev.source,
                            style: TextStyle(
                              fontSize: 12,
                              color: theme.colorScheme.primary,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
            ],

            if (item.hadithEvidence.isNotEmpty) ...[
              const SizedBox(height: 12),
              _SectionTitle(title: 'من السنة النبوية', theme: theme),
              const SizedBox(height: 6),
              for (final ev in item.hadithEvidence.take(2))
                Card(
                  margin: const EdgeInsets.only(bottom: 8),
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(
                          '«${ev.text}»',
                          style: const TextStyle(fontSize: 14, height: 1.65),
                        ),
                        if (ev.source.isNotEmpty) ...[
                          const SizedBox(height: 4),
                          Text(
                            ev.source,
                            style: TextStyle(
                              fontSize: 11.5,
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
            ],

            if (item.explanation.isNotEmpty) ...[
              const SizedBox(height: 12),
              _SectionTitle(title: 'شرح الاسم', theme: theme),
              const SizedBox(height: 6),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Text(
                    item.explanation,
                    style: const TextStyle(fontSize: 14, height: 1.75),
                  ),
                ),
              ),
            ],

            const SizedBox(height: 10),
            Text(
              'المصدر: شرح أسماء الله الحسنى في ضوء الكتاب والسنة — د. سعيد بن علي بن وهف القحطاني',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 11.5,
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _NameCard extends StatelessWidget {
  const _NameCard({
    required this.item,
    required this.onTap,
  });

  final NameOfAllah item;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(18),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                    decoration: BoxDecoration(
                      color: theme.colorScheme.secondaryContainer,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      toArabicDigitsExtras(item.id),
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w800,
                        color: theme.colorScheme.onSecondaryContainer,
                      ),
                    ),
                  ),
                  const Spacer(),
                  Icon(
                    Icons.auto_awesome_rounded,
                    size: 15,
                    color: AppColors.goldPrimary.withValues(alpha: 0.75),
                  ),
                ],
              ),
              const Spacer(),
              Text(
                item.nameArabic,
                textAlign: TextAlign.center,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontFamily: 'Amiri',
                  fontSize: 28,
                  fontWeight: FontWeight.w700,
                  color: theme.colorScheme.primary,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                item.meaning,
                textAlign: TextAlign.center,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 11.5,
                  height: 1.35,
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              const Spacer(),
            ],
          ),
        ),
      ),
    );
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle({
    required this.title,
    required this.theme,
  });

  final String title;
  final ThemeData theme;

  @override
  Widget build(BuildContext context) {
    return Text(
      title,
      style: theme.textTheme.titleSmall?.copyWith(
        fontWeight: FontWeight.w800,
        color: theme.colorScheme.primary,
      ),
    );
  }
}
