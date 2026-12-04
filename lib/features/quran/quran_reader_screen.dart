import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/platform/noor_actions_client.dart';
import 'mushaf_page_reader.dart';
import 'quran_models.dart';
import 'quran_providers.dart';

/// Quran Reader host presenting the 604-page Madinah Mushaf with Tafsir,
/// bookmarks, audio read-along, last-read sync, and optional screen wake-lock.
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
  late final int _sura = widget.initialSura.clamp(1, 114);
  late final int _aya = widget.initialAya.clamp(1, 286);
  late final int _page = widget.initialPage.clamp(1, 604);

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
            mode: QuranReadingMode.mushaf,
            suraName: ayah?.suraName,
          );
    });
  }

  @override
  void dispose() {
    unawaited(const NoorActionsClient().setKeepScreenOn(false));
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MushafPageReader(
      key: ValueKey('mushaf_${_page}_${_sura}_$_aya'),
      initialPage: _page,
      initialHighlightedSura: _sura,
      initialHighlightedAya: _aya,
    );
  }
}
