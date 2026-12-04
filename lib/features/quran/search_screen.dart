import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_colors.dart';
import 'quran_models.dart';
import 'quran_providers.dart';

/// Instant offline FTS5 search screen across all 6,236 Quranic ayahs.
class QuranSearchScreen extends ConsumerStatefulWidget {
  const QuranSearchScreen({super.key});

  @override
  ConsumerState<QuranSearchScreen> createState() => _QuranSearchScreenState();
}

class _QuranSearchScreenState extends ConsumerState<QuranSearchScreen> {
  final TextEditingController _controller = TextEditingController();
  Timer? _debounce;
  List<QuranSearchHit> _results = const [];
  bool _loading = false;
  String _lastQuery = '';

  static const _quickChips = [
    'الله الصمد',
    'الحي القيوم',
    'الحمد لله رب العالمين',
    'ان مع العسر يسرا',
    'ادعوني استجب لكم',
  ];

  @override
  void dispose() {
    _debounce?.cancel();
    _controller.dispose();
    super.dispose();
  }

  void _onQueryChanged(String value) {
    _debounce?.cancel();
    final trimmed = value.trim();
    if (trimmed.isEmpty) {
      setState(() {
        _lastQuery = '';
        _results = const [];
        _loading = false;
      });
      return;
    }
    _debounce = Timer(const Duration(milliseconds: 140), () {
      unawaited(_runSearch(trimmed));
    });
  }

  Future<void> _runSearch(String query) async {
    setState(() {
      _loading = true;
      _lastQuery = query;
    });
    final hits = await ref.read(quranRepositoryProvider).searchAyahs(query);
    if (!mounted) return;
    setState(() {
      _results = hits;
      _loading = false;
    });
  }

  Future<void> _openHit(QuranSearchHit hit, QuranReadingMode mode) async {
    final repo = ref.read(quranRepositoryProvider);
    final page = mode == QuranReadingMode.mushaf
        ? await repo.getMushafPageForAyah(hit.sura, hit.aya)
        : hit.page;
    if (!mounted) return;
    context.push(
      '/quran/read?mode=${mode.key}&sura=${hit.sura}&aya=${hit.aya}&page=$page',
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final preferredMode = ref.watch(lastReadProvider).mode;

    return Scaffold(
      appBar: AppBar(
        title: TextField(
          controller: _controller,
          autofocus: true,
          textDirection: TextDirection.rtl,
          decoration: const InputDecoration(
            hintText: 'ابحث في القرآن الكريم (بدون تشكيل)...',
            border: InputBorder.none,
          ),
          onChanged: _onQueryChanged,
        ),
        actions: [
          if (_controller.text.isNotEmpty)
            IconButton(
              tooltip: 'مسح البحث',
              onPressed: () {
                _controller.clear();
                _onQueryChanged('');
              },
              icon: const Icon(Icons.close_rounded),
            ),
        ],
      ),
      body: Column(
        children: [
          if (_lastQuery.isEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'بحث فوري غير متصل بالكلمات والجمل القرآنية',
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final sample in _quickChips)
                        ActionChip(
                          label: Text(sample),
                          onPressed: () {
                            _controller.text = sample;
                            unawaited(_runSearch(sample));
                          },
                        ),
                    ],
                  ),
                ],
              ),
            ),
          if (_loading)
            const LinearProgressIndicator()
          else if (_lastQuery.isNotEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              child: Row(
                children: [
                  Text(
                    _results.isEmpty
                        ? 'لا توجد نتائج مطابقة'
                        : 'النتائج: ${toArabicDigits(_results.length)}${_results.length >= 80 ? '+' : ''}',
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
          Expanded(
            child: ListView.separated(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
              itemCount: _results.length,
              separatorBuilder: (_, _) => const SizedBox(height: 10),
              itemBuilder: (context, index) {
                final hit = _results[index];
                return Card(
                  child: InkWell(
                    borderRadius: BorderRadius.circular(18),
                    onTap: () => unawaited(_openHit(hit, preferredMode)),
                    child: Padding(
                      padding: const EdgeInsets.all(14),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Row(
                            children: [
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 9,
                                  vertical: 4,
                                ),
                                decoration: BoxDecoration(
                                  color: theme.colorScheme.primaryContainer,
                                  borderRadius: BorderRadius.circular(10),
                                ),
                                child: Text(
                                  'سورة ${hit.suraName} · آية ${toArabicDigits(hit.aya)}',
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w700,
                                    color:
                                        theme.colorScheme.onPrimaryContainer,
                                  ),
                                ),
                              ),
                              const Spacer(),
                              TextButton.icon(
                                onPressed: () => unawaited(
                                  _openHit(hit, QuranReadingMode.mushaf),
                                ),
                                icon: const Icon(
                                  Icons.menu_book_outlined,
                                  size: 16,
                                ),
                                label: Text(
                                  'ص ${toArabicDigits(hit.page)}',
                                  style: const TextStyle(fontSize: 12),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          Text(
                            formatQuranTextForDisplay(hit.textUthmani),
                            textDirection: TextDirection.rtl,
                            textAlign: TextAlign.start,
                            strutStyle: const StrutStyle(
                              fontFamily: 'UthmanicHafs',
                              fontSize: 23,
                              height: 2.15,
                              forceStrutHeight: true,
                            ),
                            textHeightBehavior: const TextHeightBehavior(
                              applyHeightToFirstAscent: true,
                              applyHeightToLastDescent: true,
                              leadingDistribution: TextLeadingDistribution.even,
                            ),
                            style: TextStyle(
                              fontFamily: 'UthmanicHafs',
                              fontSize: 23,
                              height: 2.15,
                              color: theme.colorScheme.onSurface,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.end,
                            children: [
                              TextButton(
                                onPressed: () => unawaited(
                                  _openHit(hit, QuranReadingMode.verseList),
                                ),
                                child: const Text(
                                  'عرض في الآيات والتفسير',
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: AppColors.goldPrimary,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
