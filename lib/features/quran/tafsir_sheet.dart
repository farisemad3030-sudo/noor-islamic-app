import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'mushaf/mushaf_bottom_sheet.dart';
import 'quran_models.dart';

export 'mushaf/mushaf_bottom_sheet.dart';

/// Shared entry point opening the 3-snap Contextual Action & Al-Tafsir Al-Muyassar
/// bottom sheet across both Mushaf (604-page) and Verse-list reading modes.
Future<void> showAyahTafsirSheet({
  required BuildContext context,
  required WidgetRef ref,
  required AyahItem ayah,
  ValueChanged<AyahItem>? onActiveAyahChanged,
}) {
  return showMushafAyahBottomSheet(
    context: context,
    ref: ref,
    initialAyah: ayah,
    onActiveAyahChanged: onActiveAyahChanged,
  );
}
