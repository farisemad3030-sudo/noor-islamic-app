import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/platform/noor_actions_client.dart';
import 'mushaf_page_reader.dart';
import 'quran_models.dart';
import 'quran_providers.dart';
import 'verse_list_reader.dart';

/// Unified Quran Reader host managing seamless switching between
/// 604-page Madinah Mushaf and Verse-by-Verse reading modes while keeping
/// last-read position synced and screen awake as configured.
class QuranReaderScreen extends ConsumerStatefulWidget {
  const QuranReaderScreen({
    super.key,
    required this.initialMode,
    required this.initialSura,
    required this.initialAya,
    required this.initialPage,
  });

  final QuranReadingMode initialMode;
  final int initialSura;
  final int initialAya;
  final int initialPage;

  @override
  ConsumerState<QuranReaderScreen> createState() => _QuranReaderScreenState();
}

class _QuranReaderScreenState extends ConsumerState<QuranReaderScreen> {
  late QuranReadingMode _mode = widget.initialMode;
  late int _sura = widget.initialSura.clamp(1, 114);
  late int _aya = widget.initialAya.clamp(1, 286);
  late int _page = widget.initialPage.clamp(1, 604);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;
      final keepAwake = ref.read(keepScreenOnProvider);
      unawaited(const NoorActionsClient().setKeepScreenOn(keepAwake));
      final ayah = await ref.read(quranRepositoryProvider).getAyah(_sura, _aya);
      if (!mounted) return;
      await ref.read(lastReadProvider.notifier).savePosition(
            sura: _sura,
            aya: _aya,
            page: _page,
            mode: _mode,
            suraName: ayah?.suraName,
          );
    });
  }

  @override
  void dispose() {
    unawaited(const NoorActionsClient().setKeepScreenOn(false));
    super.dispose();
  }

  Future<void> _switchToMushaf(int sura, int aya, int fallbackPage) async {
    final mushafPage =
        await ref.read(quranRepositoryProvider).getMushafPageForAyah(sura, aya);
    if (!mounted) return;
    final targetPage = mushafPage > 0 ? mushafPage : fallbackPage;
    setState(() {
      _sura = sura;
      _aya = aya;
      _page = targetPage;
      _mode = QuranReadingMode.mushaf;
    });
    unawaited(
      ref.read(lastReadProvider.notifier).savePosition(
            sura: sura,
            aya: aya,
            page: targetPage,
            mode: QuranReadingMode.mushaf,
          ),
    );
  }

  void _switchToVerseList(int sura, int aya) {
    setState(() {
      _sura = sura;
      _aya = aya;
      _mode = QuranReadingMode.verseList;
    });
    unawaited(
      ref.read(lastReadProvider.notifier).savePosition(
            sura: sura,
            aya: aya,
            page: _page,
            mode: QuranReadingMode.verseList,
          ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_mode == QuranReadingMode.verseList) {
      return VerseListReader(
        key: ValueKey('verse_${_sura}_$_aya'),
        initialSura: _sura,
        initialAya: _aya,
        onSwitchToMushaf: (sura, aya, page) {
          unawaited(_switchToMushaf(sura, aya, page));
        },
      );
    }

    return MushafPageReader(
      key: ValueKey('mushaf_${_page}_${_sura}_$_aya'),
      initialPage: _page,
      initialHighlightedSura: _sura,
      initialHighlightedAya: _aya,
      onSwitchToVerseList: _switchToVerseList,
    );
  }
}
