import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/storage/theme_provider.dart';
import '../../../core/theme/app_colors.dart';

/// Semantic reading paper modes for the 604-page Madinah Mushaf, modeled after
/// Section 1.3 of the Production Quran Architecture Guide while preserving
/// Noor's signature Emerald & Gold identity.
enum MushafPaperTheme {
  /// Classic Madinah cream paper (`#FFFDF5`) with deep charcoal calligraphy.
  day,

  /// Warm heritage parchment (`#F4EAD5`) with espresso ink for low-glare daytime reading.
  sepia,

  /// Noor's signature deep emerald night paper (`#0A1712`) with warm ivory ink.
  nightEmerald,

  /// True AMOLED-safe dark slate/black (`#121212`) with soft off-white ink (`#E6E2D8`).
  amoled;

  String get storageKey => name;

  bool get isDark => this == nightEmerald || this == amoled;

  String get labelAr => switch (this) {
        MushafPaperTheme.day => 'نهاري كلاسيكي',
        MushafPaperTheme.sepia => 'ورق دافئ (سيبيا)',
        MushafPaperTheme.nightEmerald => 'ليلي زمردي',
        MushafPaperTheme.amoled => 'ليلي داكن (AMOLED)',
      };

  static MushafPaperTheme? tryParse(String? raw) {
    for (final mode in MushafPaperTheme.values) {
      if (mode.storageKey == raw) return mode;
    }
    // Backward compatibility with legacy v2 'light'/'dark' storage values.
    return switch (raw) {
      'light' => MushafPaperTheme.day,
      'dark' => MushafPaperTheme.nightEmerald,
      _ => null,
    };
  }
}

/// Immutable semantic color & GPU tint tokens for all 4 compositing layers
/// of the Mushaf page canvas (Layer 0 Paper -> Layer 1 Highlight -> Layer 2 Chrome -> Layer 3 Ink).
@immutable
class MushafThemeData {
  const MushafThemeData({
    required this.mode,
    required this.paperBg,
    required this.inkColor,
    required this.ornamentPrimary,
    required this.audioHighlightFill,
    required this.audioHighlightStroke,
    required this.selectionHighlightFill,
    required this.selectionHighlightStroke,
    required this.bookmarkHighlightFill,
    required this.chromeBg,
    required this.chromeFg,
    required this.chromeMuted,
    required this.chromeAccent,
    required this.chromeBorder,
    this.artworkColorFilter,
    this.artworkTargetInk,
    this.artworkTargetOrnament,
  });

  final MushafPaperTheme mode;

  /// Layer 0: Solid paper background color.
  final Color paperBg;

  /// Layer 3: Semantic calligraphy ink color.
  final Color inkColor;

  /// Layer 2: Primary decorative border, surah banner & juz ornament color.
  final Color ornamentPrimary;

  /// Layer 1 (under ink): Active audio read-along ayah fill & subtle border.
  final Color audioHighlightFill;
  final Color audioHighlightStroke;

  /// Layer 1 (under ink): User-tapped ayah selection fill & subtle border.
  final Color selectionHighlightFill;
  final Color selectionHighlightStroke;

  /// Layer 1 (under ink): Subtle persistent bookmark indicator fill.
  final Color bookmarkHighlightFill;

  /// Reader chrome (AppBar, BottomBar, floating pills).
  final Color chromeBg;
  final Color chromeFg;
  final Color chromeMuted;
  final Color chromeAccent;
  final Color chromeBorder;

  /// Calibrated GPU [ColorFilter] mapping the bundled two-ink KFGQPC 1441H
  /// transparent PNGs (`ink=(24,22,20)`, `ornament=(191,232,193)`) directly to
  /// `(inkColor, ornamentPrimary)` with zero alpha-edge halos (`null` for [MushafPaperTheme.day]).
  final ColorFilter? artworkColorFilter;

  /// Exact target ink & ornament colors used by CPU `PLTE` palette recoloring
  /// (`null` for [MushafPaperTheme.day], which uses the native KFGQPC inks).
  final Color? artworkTargetInk;
  final Color? artworkTargetOrnament;

  bool get requiresArtworkRecolor =>
      artworkTargetInk != null && artworkTargetOrnament != null;

  bool get isDark => mode.isDark;

  /// Pure `BlendMode.srcIn` semantic tint filter for monochrome glyph/vector layers.
  ColorFilter get inkSrcInFilter => ColorFilter.mode(inkColor, BlendMode.srcIn);

  /// Pure `BlendMode.srcIn` semantic tint filter for monochrome ornament layers.
  ColorFilter get ornamentSrcInFilter =>
      ColorFilter.mode(ornamentPrimary, BlendMode.srcIn);

  /// Exact closed-form affine 4x5 color matrix mapping KFGQPC two-ink unpremultiplied
  /// chromaticities `C_ink = (24, 22, 20)` -> [targetInk] and
  /// `C_orn = (191, 232, 193)` -> [targetOrnament] while preserving alpha `1.0`
  /// untouched (`[0, 0, 0, 1, 0]`).
  static ColorFilter buildTwoInkColorFilter({
    required Color targetInk,
    required Color targetOrnament,
  }) {
    final ri = (targetInk.r * 255.0).roundToDouble();
    final gi = (targetInk.g * 255.0).roundToDouble();
    final bi = (targetInk.b * 255.0).roundToDouble();

    final ro = (targetOrnament.r * 255.0).roundToDouble();
    final go = (targetOrnament.g * 255.0).roundToDouble();
    final bo = (targetOrnament.b * 255.0).roundToDouble();

    final mR = (ro - ri) / (191.0 - 24.0);
    final oR = ri - 24.0 * mR;

    final mG = (go - gi) / (232.0 - 22.0);
    final oG = gi - 22.0 * mG;

    final mB = (bo - bi) / (193.0 - 20.0);
    final oB = bi - 20.0 * mB;

    return ColorFilter.matrix(<double>[
      mR, 0, 0, 0, oR,
      0, mG, 0, 0, oG,
      0, 0, mB, 0, oB,
      0, 0, 0, 1, 0,
    ]);
  }

  /// Classic Madinah Mushaf cream paper (`#FFFDF5`).
  /// Uses `artworkColorFilter: null` so original KFGQPC inks render with zero GPU filter overhead.
  static const MushafThemeData day = MushafThemeData(
    mode: MushafPaperTheme.day,
    paperBg: Color(0xFFFBF8F0),
    inkColor: Color(0xFF181614),
    ornamentPrimary: Color(0xFF1F6E58),
    audioHighlightFill: Color(0x361F6E58), // 21% emerald-teal behind ink
    audioHighlightStroke: Color(0x661F6E58),
    selectionHighlightFill: Color(0x42C8A24B), // 26% Noor Gold behind ink
    selectionHighlightStroke: Color(0x73C8A24B),
    bookmarkHighlightFill: Color(0x22C8A24B),
    chromeBg: Color(0xFFFFFFFF),
    chromeFg: AppColors.lightTextPrimary,
    chromeMuted: AppColors.lightTextSecondary,
    chromeAccent: AppColors.emeraldPrimary,
    chromeBorder: Color(0xFFE3E0D5),
    artworkColorFilter: null,
  );

  /// Warm Sepia parchment (`#F4EAD5`) with strictly positive monotonic ink & frame warming.
  static final MushafThemeData sepia = MushafThemeData(
    mode: MushafPaperTheme.sepia,
    paperBg: const Color(0xFFF4EAD5),
    inkColor: const Color(0xFF2B2118),
    ornamentPrimary: const Color(0xFF7A5C3E),
    audioHighlightFill: const Color(0x368C6239), // 21% warm amber behind ink
    audioHighlightStroke: const Color(0x668C6239),
    selectionHighlightFill: const Color(0x45C49A2E),
    selectionHighlightStroke: const Color(0x75C49A2E),
    bookmarkHighlightFill: const Color(0x248C6239),
    chromeBg: const Color(0xFFFAF3E3),
    chromeFg: const Color(0xFF2B2118),
    chromeMuted: const Color(0xFF6B5744),
    chromeAccent: const Color(0xFF7A5C3E),
    chromeBorder: const Color(0xFFE0D2B8),
    artworkColorFilter: buildTwoInkColorFilter(
      targetInk: const Color(0xFF2B2118),
      targetOrnament: const Color(0xFFD5C29D),
    ),
    artworkTargetInk: const Color(0xFF2B2118),
    artworkTargetOrnament: const Color(0xFFD5C29D),
  );

  /// Noor's signature Deep Emerald Night paper (`#0A1712`) with warm ivory calligraphy.
  static final MushafThemeData nightEmerald = MushafThemeData(
    mode: MushafPaperTheme.nightEmerald,
    paperBg: const Color(0xFF0A1712),
    inkColor: const Color(0xFFF3EFE4),
    ornamentPrimary: const Color(0xFF1A543D),
    audioHighlightFill: const Color(0x424DB6AC), // 26% luminous teal behind ink
    audioHighlightStroke: const Color(0x754DB6AC),
    selectionHighlightFill: const Color(0x4CC8A24B), // 30% Noor Gold behind ink
    selectionHighlightStroke: const Color(0x80E7CE8A),
    bookmarkHighlightFill: const Color(0x28C8A24B),
    chromeBg: AppColors.darkSurface,
    chromeFg: AppColors.darkTextPrimary,
    chromeMuted: AppColors.darkTextSecondary,
    chromeAccent: AppColors.goldBright,
    chromeBorder: AppColors.darkBorder,
    artworkColorFilter: buildTwoInkColorFilter(
      targetInk: const Color(0xFFF3EFE4),
      targetOrnament: const Color(0xFF1A543D),
    ),
    artworkTargetInk: const Color(0xFFF3EFE4),
    artworkTargetOrnament: const Color(0xFF1A543D),
  );

  /// AMOLED-safe dark reading mode (`#121212` paper + `#E6E2D8` soft off-white ink
  /// per Architecture Guide §1.3 to prevent OLED smearing and eye halation).
  static final MushafThemeData amoled = MushafThemeData(
    mode: MushafPaperTheme.amoled,
    paperBg: const Color(0xFF121212),
    inkColor: const Color(0xFFE6E2D8),
    ornamentPrimary: const Color(0xFF244B42),
    audioHighlightFill: const Color(0x3D4DB6AC),
    audioHighlightStroke: const Color(0x6E4DB6AC),
    selectionHighlightFill: const Color(0x47E0B84C),
    selectionHighlightStroke: const Color(0x7AE0B84C),
    bookmarkHighlightFill: const Color(0x26E0B84C),
    chromeBg: const Color(0xFF181818),
    chromeFg: const Color(0xFFE6E2D8),
    chromeMuted: const Color(0xFFA09D96),
    chromeAccent: AppColors.goldBright,
    chromeBorder: const Color(0xFF2C2C2C),
    artworkColorFilter: buildTwoInkColorFilter(
      targetInk: const Color(0xFFE6E2D8),
      targetOrnament: const Color(0xFF244B42),
    ),
    artworkTargetInk: const Color(0xFFE6E2D8),
    artworkTargetOrnament: const Color(0xFF244B42),
  );

  /// Resolves the semantic [MushafThemeData] for [mode].
  static MushafThemeData of(MushafPaperTheme mode) => switch (mode) {
        MushafPaperTheme.day => day,
        MushafPaperTheme.sepia => sepia,
        MushafPaperTheme.nightEmerald => nightEmerald,
        MushafPaperTheme.amoled => amoled,
      };

  /// Resolves the effective [MushafThemeData] given an optional user override
  /// and the ambient app/system brightness.
  static MushafThemeData resolve({
    required MushafPaperTheme? overrideMode,
    required Brightness ambientBrightness,
  }) {
    final effective = overrideMode ??
        (ambientBrightness == Brightness.dark
            ? MushafPaperTheme.nightEmerald
            : MushafPaperTheme.day);
    return of(effective);
  }
}

/// Persisted user preference for the Mushaf paper theme (`null` = follow app theme).
class MushafPaperThemeNotifier extends Notifier<MushafPaperTheme?> {
  static const _storageKey = 'noor_mushaf_paper_theme_v3';
  static const _legacyStorageKey = 'noor_mushaf_paper_mode_v2';

  @override
  MushafPaperTheme? build() {
    final prefs = ref.watch(sharedPreferencesProvider);
    final raw =
        prefs.getString(_storageKey) ?? prefs.getString(_legacyStorageKey);
    return MushafPaperTheme.tryParse(raw);
  }

  Future<void> setTheme(MushafPaperTheme? theme) async {
    state = theme;
    final prefs = ref.read(sharedPreferencesProvider);
    if (theme == null) {
      await prefs.remove(_storageKey);
    } else {
      await prefs.setString(_storageKey, theme.storageKey);
    }
  }

  /// Quick toggle between Day and Night Emerald from the reader toolbar.
  Future<void> toggleLightDark({required bool currentlyDark}) async {
    await setTheme(
      currentlyDark ? MushafPaperTheme.day : MushafPaperTheme.nightEmerald,
    );
  }

  /// Cycles through all 4 reading paper modes (`day -> sepia -> nightEmerald -> amoled`).
  Future<void> cycleNext({required Brightness ambientBrightness}) async {
    final current = state ??
        (ambientBrightness == Brightness.dark
            ? MushafPaperTheme.nightEmerald
            : MushafPaperTheme.day);
    const values = MushafPaperTheme.values;
    final next = values[(current.index + 1) % values.length];
    await setTheme(next);
  }
}

final mushafPaperThemeProvider =
    NotifierProvider<MushafPaperThemeNotifier, MushafPaperTheme?>(
  MushafPaperThemeNotifier.new,
);
