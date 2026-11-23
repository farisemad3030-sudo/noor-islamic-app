import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_colors.dart';
import '../quran/quran_models.dart';
import 'audio_models.dart';
import 'audio_providers.dart';

/// §7.5 Full-Surah Reciters Library (`mp3quran.net` API v3 with offline cache,
/// Arabic diacritic-insensitive search, riwayah filter chips, and favorites).
class RecitersScreen extends ConsumerStatefulWidget {
  const RecitersScreen({super.key});

  @override
  ConsumerState<RecitersScreen> createState() => _RecitersScreenState();
}

class _RecitersScreenState extends ConsumerState<RecitersScreen> {
  final TextEditingController _searchController = TextEditingController();
  String _query = '';
  String _riwayahFilter = 'الكل';
  bool _favoritesOnly = false;

  static const _riwayahChips = ['الكل', 'حفص', 'ورش', 'قالون', 'الدوري'];

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  List<Mp3QuranReciter> _applyFilters(
    List<Mp3QuranReciter> all,
    Set<int> favorites,
  ) {
    final normQuery = normalizeArabicSearchText(_query);
    return all.where((r) {
      if (_favoritesOnly && !favorites.contains(r.id)) return false;
      if (!r.matchesRiwayah(_riwayahFilter)) return false;
      if (normQuery.isNotEmpty && !r.searchName.contains(normQuery)) {
        return false;
      }
      return true;
    }).toList(growable: false);
  }

  @override
  Widget build(BuildContext context) {
    final recitersAsync = ref.watch(mp3QuranRecitersProvider);
    final favorites = ref.watch(favoriteRecitersProvider);
    final wifiOnly = ref.watch(wifiOnlyDownloadProvider);
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(
        title: const Text('مكتبة القراء والتلاوات'),
        actions: [
          IconButton(
            tooltip: wifiOnly
                ? 'التحميل عبر Wi-Fi فقط: مفعّل'
                : 'التحميل عبر Wi-Fi فقط: غير مفعّل',
            onPressed: () {
              ref.read(wifiOnlyDownloadProvider.notifier).setEnabled(!wifiOnly);
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text(
                    !wifiOnly
                        ? 'تم تفعيل التحميل عبر Wi-Fi فقط'
                        : 'تم السماح بالتحميل عبر بيانات الهاتف وWi-Fi',
                  ),
                ),
              );
            },
            icon: Icon(
              wifiOnly ? Icons.wifi_lock_rounded : Icons.wifi_rounded,
              color: wifiOnly ? AppColors.goldPrimary : null,
            ),
          ),
          IconButton(
            tooltip: 'تحديث قائمة القراء',
            onPressed: () async {
              await ref
                  .read(recitersRepositoryProvider)
                  .getMp3QuranReciters(forceRefresh: true);
              ref.invalidate(mp3QuranRecitersProvider);
            },
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
            child: TextField(
              controller: _searchController,
              textDirection: TextDirection.rtl,
              decoration: InputDecoration(
                hintText: 'ابحث باسم القارئ (مثل: المنشاوي، الحصري، العفاسي)...',
                prefixIcon: const Icon(Icons.search_rounded),
                suffixIcon: _query.isNotEmpty
                    ? IconButton(
                        onPressed: () {
                          _searchController.clear();
                          setState(() => _query = '');
                        },
                        icon: const Icon(Icons.close_rounded),
                      )
                    : null,
                filled: true,
                fillColor: theme.colorScheme.surfaceContainerLow,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(16),
                  borderSide: BorderSide(
                    color: theme.colorScheme.outlineVariant,
                  ),
                ),
              ),
              onChanged: (v) => setState(() => _query = v),
            ),
          ),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Row(
              children: [
                FilterChip(
                  avatar: Icon(
                    _favoritesOnly
                        ? Icons.favorite_rounded
                        : Icons.favorite_border_rounded,
                    size: 16,
                    color: AppColors.goldPrimary,
                  ),
                  label: Text('المفضلة (${toArabicDigits(favorites.length)})'),
                  selected: _favoritesOnly,
                  onSelected: (v) => setState(() => _favoritesOnly = v),
                ),
                const SizedBox(width: 8),
                for (final r in _riwayahChips) ...[
                  ChoiceChip(
                    label: Text(r),
                    selected: _riwayahFilter == r,
                    onSelected: (_) => setState(() => _riwayahFilter = r),
                  ),
                  const SizedBox(width: 8),
                ],
              ],
            ),
          ),
          const SizedBox(height: 8),
          Expanded(
            child: recitersAsync.when(
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (err, _) => Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.wifi_off_rounded, size: 48),
                      const SizedBox(height: 10),
                      const Text(
                        'تعذّر تحميل مكتبة القراء. تأكد من الاتصال بالإنترنت للزيارة الأولى ثم ستُحفظ محلياً.',
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: 12),
                      FilledButton(
                        onPressed: () => ref.invalidate(mp3QuranRecitersProvider),
                        child: const Text('إعادة المحاولة'),
                      ),
                    ],
                  ),
                ),
              ),
              data: (allReciters) {
                if (allReciters.isEmpty) {
                  return Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(Icons.cloud_off_rounded, size: 48),
                          const SizedBox(height: 10),
                          const Text(
                            'قائمة القراء غير محفوظة محلياً بعد. اتصل بالإنترنت واضغط تحديث.',
                            textAlign: TextAlign.center,
                          ),
                          const SizedBox(height: 12),
                          FilledButton(
                            onPressed: () =>
                                ref.invalidate(mp3QuranRecitersProvider),
                            child: const Text('تحديث القائمة'),
                          ),
                        ],
                      ),
                    ),
                  );
                }

                final filtered = _applyFilters(allReciters, favorites);
                if (filtered.isEmpty) {
                  return const Center(
                    child: Text('لا يوجد قارئ مطابق للبحث الحالي.'),
                  );
                }

                return ListView.separated(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
                  itemCount: filtered.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 8),
                  itemBuilder: (context, index) {
                    final reciter = filtered[index];
                    final isFav = favorites.contains(reciter.id);
                    final primary = reciter.primaryMoshaf;

                    return Card(
                      child: ListTile(
                        leading: CircleAvatar(
                          backgroundColor: theme.colorScheme.primaryContainer,
                          foregroundColor: theme.colorScheme.onPrimaryContainer,
                          child: Text(
                            reciter.letter.isNotEmpty
                                ? reciter.letter
                                : reciter.name.characters.first,
                            style: const TextStyle(fontWeight: FontWeight.w800),
                          ),
                        ),
                        title: Text(
                          reciter.name,
                          style: const TextStyle(fontWeight: FontWeight.w800),
                        ),
                        subtitle: Text(
                          primary != null
                              ? '${primary.name} · ${toArabicDigits(primary.surahList.length)} سورة${reciter.moshafs.length > 1 ? ' (+${toArabicDigits(reciter.moshafs.length - 1)} رواية)' : ''}'
                              : '',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 12),
                        ),
                        trailing: IconButton(
                          tooltip: isFav
                              ? 'إزالة من المفضلة'
                              : 'إضافة للمفضلة',
                          onPressed: () => ref
                              .read(favoriteRecitersProvider.notifier)
                              .toggle(reciter.id),
                          icon: Icon(
                            isFav
                                ? Icons.favorite_rounded
                                : Icons.favorite_border_rounded,
                            color: isFav ? AppColors.goldPrimary : null,
                          ),
                        ),
                        onTap: () =>
                            context.push('/audio/reciter/${reciter.id}'),
                      ),
                    );
                  },
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
