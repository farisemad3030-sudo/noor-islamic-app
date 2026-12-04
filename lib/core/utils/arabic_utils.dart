/// Shared Arabic text, Eastern Arabic-Indic digit, and ISO date-key helpers
/// used across Prayer, Quran, Azkar, and Extras modules.
abstract final class ArabicUtils {
  static const _digits = <String, String>{
    '0': '٠',
    '1': '١',
    '2': '٢',
    '3': '٣',
    '4': '٤',
    '5': '٥',
    '6': '٦',
    '7': '٧',
    '8': '٨',
    '9': '٩',
  };

  /// Converts Western ASCII digits in [value] to Eastern Arabic-Indic digits (`٠..٩`).
  static String toArabicDigits(Object value) {
    final raw = value.toString();
    final buf = StringBuffer();
    for (var i = 0; i < raw.length; i++) {
      final ch = raw[i];
      buf.write(_digits[ch] ?? ch);
    }
    return buf.toString();
  }

  /// Strips Arabic tashkeel/diacritics & tatweel and normalizes Alef, Alif Maksura,
  /// and Ta Marbuta for diacritic-insensitive search without mutating display text.
  static String normalizeForSearch(String input) {
    var s = input.replaceAll(RegExp(r'[\u064B-\u065F\u0670\u06D6-\u06ED\u0640]'), '');
    s = s
        .replaceAll('أ', 'ا')
        .replaceAll('إ', 'ا')
        .replaceAll('آ', 'ا')
        .replaceAll('ٱ', 'ا')
        .replaceAll('ى', 'ي')
        .replaceAll('ة', 'ه');
    return s.replaceAll(RegExp(r'\s+'), ' ').trim();
  }

  /// Formats a local calendar day as canonical `yyyy-MM-dd`.
  static String formatDayKey(DateTime day) {
    final y = day.year.toString().padLeft(4, '0');
    final m = day.month.toString().padLeft(2, '0');
    final d = day.day.toString().padLeft(2, '0');
    return '$y-$m-$d';
  }
}
