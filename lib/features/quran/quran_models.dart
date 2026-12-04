import '../../core/utils/arabic_utils.dart';

/// Converts Western digits `0..9` into Eastern Arabic-Indic digits `٠..٩`.
String toArabicDigits(Object value) => ArabicUtils.toArabicDigits(value);

/// Returns the traditional Arabic Juz title (`الجزء الأول` .. `الجزء الثلاثون`).
String juzTitleAr(int juz) {
  const names = <String>[
    'الجزء الأول',
    'الجزء الثاني',
    'الجزء الثالث',
    'الجزء الرابع',
    'الجزء الخامس',
    'الجزء السادس',
    'الجزء السابع',
    'الجزء الثامن',
    'الجزء التاسع',
    'الجزء العاشر',
    'الجزء الحادي عشر',
    'الجزء الثاني عشر',
    'الجزء الثالث عشر',
    'الجزء الرابع عشر',
    'الجزء الخامس عشر',
    'الجزء السادس عشر',
    'الجزء السابع عشر',
    'الجزء الثامن عشر',
    'الجزء التاسع عشر',
    'الجزء العشرون',
    'الجزء الحادي والعشرون',
    'الجزء الثاني والعشرون',
    'الجزء الثالث والعشرون',
    'الجزء الرابع والعشرون',
    'الجزء الخامس والعشرون',
    'الجزء السادس والعشرون',
    'الجزء السابع والعشرون',
    'الجزء الثامن والعشرون',
    'الجزء التاسع والعشرون',
    'الجزء الثلاثون',
  ];
  if (juz >= 1 && juz <= names.length) return names[juz - 1];
  return 'الجزء ${toArabicDigits(juz)}';
}

/// Normalizes Arabic text for diacritic-insensitive Quran FTS5 queries.
String normalizeArabicSearchText(String input) {
  var s = input.replaceAll(
    RegExp(r'[\u064B-\u065F\u0670\u06D6-\u06ED\u0640]'),
    '',
  );
  s = s
      .replaceAll('أ', 'ا')
      .replaceAll('إ', 'ا')
      .replaceAll('آ', 'ا')
      .replaceAll('ٱ', 'ا')
      .replaceAll('ؤ', 'و')
      .replaceAll('ئ', 'ي')
      .replaceAll('ى', 'ي')
      .replaceAll('ة', 'ه')
      .replaceAll('ـٔ', '')
      .replaceAll('ء', '');
  return s.replaceAll(RegExp(r'\s+'), ' ').trim();
}

/// Display-only helper that adapts canonical Tanzil Uthmani Unicode for the
/// official King Fahd Complex (`KFGQPC Uthmanic Script HAFS` — عثمان طه) font:
/// - Maps Tanzil sukun (`U+0652`) -> Mushaf head-of-khah sukun (`U+06E1`).
/// - Maps Tanzil rounded zero (`U+06DF`) -> KFGQPC rounded zero (`U+0652`) so
///   words like `وَءَاتُوا۟` and `خُذُوا۟` never render dotted circles.
/// - Maps Tanzil tanwin + iqlab meem (`ٌۢ`, `ًۢ`, `ٍۭ`) -> KFGQPC single vowel
///   + iqlab meem (`ُۢ`, `َۢ`, `ِۭ`), matching the printed Madinah Mushaf across
///   all 339 tanwin-iqlab positions (e.g. `أَمْوَٰتُۢ` in 2:154).
/// - Maps the 2 single-occurrence marks (`52:37` `U+06E3` -> `U+06DC`,
///   `12:11` `U+06EB` -> `U+06EC`) to their KFGQPC v18 glyph slots.
/// - Inserts connecting Tatweel (`ـ`, `U+0640`) between fatha (`U+064E`) and
///   superscript alef + maddah (`U+0670 U+0653`) on dual-joining letters
///   (e.g. `فَأُو۟لَـٰٓئِكَ`, `يَـٰٓأَيُّهَا`, `هَـٰٓؤُلَآءِ`, `ٱلتَّـٰٓئِبُونَ`),
///   matching KFGQPC's Madinah Mushaf encoding so fatha and maddah never collide.
/// - Drops Tanzil's connecting Tatweel (`ـ`, `U+0640`) inside Lam + Hamza + Alef
///   sequences (e.g. `ٱلْـَٔاخِرِ`, `بِٱلْـَٔاخِرَةِ`, `ٱلْـَٔايَٰتِ`, `لَّـَٔاتَيْنَٰهُم`)
///   so `UthmanicHafs.ttf` forms the authentic Madinah Mushaf Lam-Alif (`لا`)
///   ligature with the hamza nestled inside instead of a broken stretched dash.
/// - Glues Quranic waqf marks (`ۖ ۗ ۘ ۙ ۚ ۛ`, `U+06D6..U+06DB`) to the preceding
///   word using No-Break Space (`U+00A0`, natively present in `UthmanicHafs`).
///
/// Purely display-time: NEVER mutates `quran.db`, search index, or clipboard text.
final RegExp _kfgqpcDualJoinFathaMaddahRe = RegExp(
  r'([بتثجحخسشصضطظعغفقكلمنهيئ]\u0651?\u064E)(?=\u0670\u0653)',
);

final RegExp _kfgqpcLamAlefHamzaRe = RegExp(
  r'(ل[\u064B-\u065F\u0670\u06E1]*)\u0640(\u0654[\u064B-\u065F\u0670]*\u0627)',
);

String formatQuranTextForDisplay(String raw) {
  final adapted = raw
      .replaceAll('\u0652', '\u06E1')
      .replaceAll('\u06DF', '\u0652')
      .replaceAll('\u064C\u06E2', '\u064F\u06E2')
      .replaceAll('\u064B\u06E2', '\u064E\u06E2')
      .replaceAll('\u064D\u06ED', '\u0650\u06ED')
      .replaceAll('\u06E3', '\u06DC')
      .replaceAll('\u06EB', '\u06EC')
      .replaceAllMapped(_kfgqpcLamAlefHamzaRe, (m) => '${m[1]}${m[2]}')
      .replaceAllMapped(_kfgqpcDualJoinFathaMaddahRe, (m) => '${m[1]}\u0640');
  return adapted.replaceAllMapped(
    RegExp(r' ([\u06D6-\u06DB])'),
    (m) => '\u00A0${m[1]}',
  );
}

/// Strips Tanzil's leading Basmala from ayah 1 of surahs 2..114 (excluding 9)
/// when displayed under an explicit Basmala banner so it never repeats twice.
String stripLeadingBasmala(int sura, int aya, String textUthmani) {
  if (aya != 1 || sura == 1 || sura == 9) return textUthmani;
  const tanzilBasmalaVariants = <String>[
    'بِسْمِ ٱللَّهِ ٱلرَّحْمَٰنِ ٱلرَّحِيمِ ',
    // Surahs 95 & 97 include an idgham shadda on ba in Tanzil marks=true:
    'بِّسْمِ ٱللَّهِ ٱلرَّحْمَٰنِ ٱلرَّحِيمِ ',
  ];
  for (final prefix in tanzilBasmalaVariants) {
    if (textUthmani.startsWith(prefix)) {
      return textUthmani.substring(prefix.length).trim();
    }
  }
  return textUthmani;
}

enum QuranReadingMode {
  mushaf;

  String get key => name;

  static QuranReadingMode fromKey(String? value) => QuranReadingMode.mushaf;
}

class SurahInfo {
  const SurahInfo({
    required this.idx,
    required this.ayas,
    required this.start,
    required this.name,
    required this.tname,
    required this.ename,
    required this.type,
    required this.revelOrder,
    required this.rukus,
    required this.startPage,
  });

  final int idx;
  final int ayas;
  final int start;
  final String name;
  final String tname;
  final String ename;
  final String type;
  final int revelOrder;
  final int rukus;
  final int startPage;

  bool get isMeccan => type.toLowerCase() == 'meccan';
  String get revelationLabelAr => isMeccan ? 'مكية' : 'مدنية';
  String get surahLigatureCode => 'surah${idx.toString().padLeft(3, '0')}';
}

class JuzInfo {
  const JuzInfo({
    required this.idx,
    required this.sura,
    required this.aya,
    required this.suraName,
    required this.page,
  });

  final int idx;
  final int sura;
  final int aya;
  final String suraName;
  final int page;
}

class HizbQuarterInfo {
  const HizbQuarterInfo({
    required this.quarterIdx,
    required this.sura,
    required this.aya,
    required this.suraName,
    required this.page,
    required this.juz,
  });

  final int quarterIdx;
  final int sura;
  final int aya;
  final String suraName;
  final int page;
  final int juz;

  int get hizbNumber => ((quarterIdx - 1) ~/ 4) + 1;
  int get quarterInHizb => (quarterIdx - 1) % 4;
}

class AyahItem {
  const AyahItem({
    required this.sura,
    required this.aya,
    required this.page,
    required this.juz,
    required this.hizb,
    required this.sajda,
    required this.textUthmani,
    required this.textSimple,
    this.suraName = '',
  });

  final int sura;
  final int aya;
  final int page;
  final int juz;
  final int hizb;
  final int sajda;
  final String textUthmani;
  final String textSimple;
  final String suraName;

  bool get hasSajda => sajda > 0;
  String get bodyWithoutLeadingBasmala =>
      stripLeadingBasmala(sura, aya, textUthmani);
  String get key => '$sura:$aya';
}

class MushafToken {
  const MushafToken({
    required this.lineNumber,
    required this.sura,
    required this.aya,
    required this.position,
    required this.charType,
    required this.codeV2,
    required this.textUthmani,
  });

  final int lineNumber;
  final int sura;
  final int aya;
  final int position;
  final String charType;
  final String codeV2;
  final String textUthmani;

  bool get isAyahEnd => charType == 'end';
}

class MushafAyahBox {
  const MushafAyahBox({
    required this.lineNumber,
    required this.sura,
    required this.aya,
    required this.minX,
    required this.minY,
    required this.maxX,
    required this.maxY,
  });

  final int lineNumber;
  final int sura;
  final int aya;
  final double minX;
  final double minY;
  final double maxX;
  final double maxY;
}

class MushafPageData {
  const MushafPageData({
    required this.pageNumber,
    required this.juz,
    required this.hizb,
    required this.tokensByLine,
    required this.ayahs,
    required this.suraNames,
    required this.surasStartingOnPage,
    this.ayahBoxes = const <MushafAyahBox>[],
  });

  final int pageNumber;
  final int juz;
  final int hizb;
  final Map<int, List<MushafToken>> tokensByLine;
  final List<AyahItem> ayahs;
  final Map<int, String> suraNames;

  /// Surah ID -> line_number of its first verse token on this page.
  final Map<int, int> surasStartingOnPage;

  /// Pixel-exact normalized `[0..1]` Ayah bounding boxes calibrated directly
  /// from the bundled KFGQPC 1441H Mushaf PNG pages (`mushaf_ayah_box` table).
  final List<MushafAyahBox> ayahBoxes;

  String get primarySuraName =>
      ayahs.isNotEmpty ? (suraNames[ayahs.first.sura] ?? '') : '';
}

class QuranSearchHit {
  const QuranSearchHit({
    required this.sura,
    required this.aya,
    required this.page,
    required this.suraName,
    required this.textUthmani,
  });

  final int sura;
  final int aya;
  final int page;
  final String suraName;
  final String textUthmani;
}

class LastReadPosition {
  const LastReadPosition({
    required this.sura,
    required this.aya,
    required this.page,
    required this.mode,
    required this.updatedAtMs,
    this.suraName = 'الفاتحة',
  });

  final int sura;
  final int aya;
  final int page;
  final QuranReadingMode mode;
  final int updatedAtMs;
  final String suraName;

  static const initial = LastReadPosition(
    sura: 1,
    aya: 1,
    page: 1,
    mode: QuranReadingMode.mushaf,
    updatedAtMs: 0,
    suraName: 'الفاتحة',
  );

  Map<String, dynamic> toJson() => {
        'sura': sura,
        'aya': aya,
        'page': page,
        'mode': mode.key,
        'updatedAtMs': updatedAtMs,
        'suraName': suraName,
      };

  factory LastReadPosition.fromJson(Map<String, dynamic> json) {
    return LastReadPosition(
      sura: ((json['sura'] as num?)?.toInt() ?? 1).clamp(1, 114),
      aya: ((json['aya'] as num?)?.toInt() ?? 1).clamp(1, 286),
      page: ((json['page'] as num?)?.toInt() ?? 1).clamp(1, 604),
      mode: QuranReadingMode.fromKey(json['mode'] as String?),
      updatedAtMs: (json['updatedAtMs'] as num?)?.toInt() ?? 0,
      suraName: json['suraName'] as String? ?? 'الفاتحة',
    );
  }
}

class QuranBookmark {
  const QuranBookmark({
    required this.id,
    required this.sura,
    required this.aya,
    required this.page,
    required this.suraName,
    required this.excerpt,
    required this.createdAtMs,
  });

  final String id;
  final int sura;
  final int aya;
  final int page;
  final String suraName;
  final String excerpt;
  final int createdAtMs;

  Map<String, dynamic> toJson() => {
        'id': id,
        'sura': sura,
        'aya': aya,
        'page': page,
        'suraName': suraName,
        'excerpt': excerpt,
        'createdAtMs': createdAtMs,
      };

  factory QuranBookmark.fromJson(Map<String, dynamic> json) {
    return QuranBookmark(
      id: json['id'] as String,
      sura: (json['sura'] as num).toInt(),
      aya: (json['aya'] as num).toInt(),
      page: (json['page'] as num).toInt(),
      suraName: json['suraName'] as String? ?? '',
      excerpt: json['excerpt'] as String? ?? '',
      createdAtMs: (json['createdAtMs'] as num?)?.toInt() ?? 0,
    );
  }
}
