import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_colors.dart';
import '../quran_models.dart';

/// Ornamental 1441H Madinah Mushaf Surah header cartouche using KFGQPC/QUL
/// `SurahNames` calligraphy, adapting independently to light/night paper mode.
class SurahHeaderBanner extends StatelessWidget {
  const SurahHeaderBanner({
    super.key,
    required this.suraNumber,
    required this.suraName,
    this.revelationLabel,
    this.ayahCount,
    this.compact = false,
    this.nightPaperMode = false,
  });

  final int suraNumber;
  final String suraName;
  final String? revelationLabel;
  final int? ayahCount;
  final bool compact;
  final bool nightPaperMode;

  @override
  Widget build(BuildContext context) {
    final darkSurface = nightPaperMode;

    final bandColor = darkSurface
        ? const Color(0xFF15382B)
        : const Color(0xFFC5E6CC);
    final pillColor = darkSurface
        ? const Color(0xFF0D1E18)
        : const Color(0xFFFFFDF7);
    final borderColor = darkSurface
        ? AppColors.goldBright.withValues(alpha: 0.5)
        : const Color(0xFF5FA678);
    final titleInk =
        darkSurface ? AppColors.goldBright : const Color(0xFF14291E);
    final metaInk =
        darkSurface ? AppColors.darkTextSecondary : const Color(0xFF214A35);
    final ligatureCode = 'surah${suraNumber.toString().padLeft(3, '0')}';

    return Container(
      width: double.infinity,
      padding: EdgeInsets.symmetric(
        horizontal: compact ? 10 : 12,
        vertical: compact ? 2.5 : 6,
      ),
      decoration: BoxDecoration(
        color: bandColor,
        borderRadius: BorderRadius.circular(compact ? 8 : 12),
        border: Border.all(color: borderColor, width: 1.0),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            ayahCount != null
                ? 'آياتها ${toArabicDigits(ayahCount!)}'
                : 'رقم ${toArabicDigits(suraNumber)}',
            style: TextStyle(
              fontSize: compact ? 10 : 11.5,
              fontWeight: FontWeight.w700,
              color: metaInk,
            ),
          ),
          Flexible(
            child: Semantics(
              label: 'سورة $suraName',
              child: Container(
                padding: EdgeInsets.symmetric(
                  horizontal: compact ? 14 : 18,
                  vertical: compact ? 1.5 : 4,
                ),
                decoration: BoxDecoration(
                  color: pillColor,
                  borderRadius: BorderRadius.circular(24),
                  border: Border.all(
                    color: borderColor.withValues(alpha: 0.7),
                    width: 0.9,
                  ),
                ),
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    ligatureCode,
                    textDirection: TextDirection.ltr,
                    style: TextStyle(
                      fontFamily: 'SurahNames',
                      fontSize: compact ? 23 : 29,
                      height: 1.02,
                      color: titleInk,
                    ),
                  ),
                ),
              ),
            ),
          ),
          Text(
            revelationLabel ?? 'سورة $suraName',
            style: TextStyle(
              fontSize: compact ? 10 : 11.5,
              fontWeight: FontWeight.w700,
              color: metaInk,
            ),
          ),
        ],
      ),
    );
  }
}

/// Canonical Basmala banner displayed at the start of Surahs (except 1 & 9).
class BasmalaLine extends StatelessWidget {
  const BasmalaLine({
    super.key,
    this.compact = false,
    this.nightPaperMode = false,
  });

  final bool compact;
  final bool nightPaperMode;

  static const canonicalText = 'بِسْمِ ٱللَّهِ ٱلرَّحْمَٰنِ ٱلرَّحِيمِ';

  @override
  Widget build(BuildContext context) {
    final isDark = nightPaperMode;
    return Center(
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Text(
          formatQuranTextForDisplay(canonicalText),
          textAlign: TextAlign.center,
          textDirection: TextDirection.rtl,
          style: TextStyle(
            fontFamily: 'UthmanicHafs',
            fontSize: compact ? 23 : 27,
            height: 1.6,
            color: isDark ? const Color(0xFFF3EFE4) : const Color(0xFF181612),
          ),
        ),
      ),
    );
  }
}
