import 'package:material_ui/material_ui.dart';

import 'app_colors.dart';

abstract final class AppTheme {
  static const _fontFamily = 'NotoSansArabic';
  static const readingFontFamily = 'Amiri';
  static const quranFontFamily = 'UthmanicHafs';

  static ThemeData get light {
    const colorScheme = ColorScheme(
      brightness: Brightness.light,
      primary: AppColors.emeraldPrimary,
      onPrimary: Colors.white,
      primaryContainer: Color(0xFFD6EDE4),
      onPrimaryContainer: AppColors.emeraldDeep,
      secondary: AppColors.goldDark,
      onSecondary: Colors.white,
      secondaryContainer: AppColors.goldTint,
      onSecondaryContainer: Color(0xFF533D0B),
      tertiary: AppColors.emeraldSoft,
      onTertiary: Colors.white,
      error: AppColors.danger,
      onError: Colors.white,
      surface: AppColors.lightSurface,
      onSurface: AppColors.lightTextPrimary,
      surfaceContainerHighest: AppColors.lightSurfaceVariant,
      onSurfaceVariant: AppColors.lightTextSecondary,
      outline: AppColors.lightBorder,
      outlineVariant: Color(0xFFEBE6D9),
      shadow: Color(0x14072A20),
    );

    return _buildTheme(
      colorScheme: colorScheme,
      scaffoldBackground: AppColors.lightBackground,
      cardBorder: AppColors.lightBorder,
    );
  }

  static ThemeData get dark {
    const colorScheme = ColorScheme(
      brightness: Brightness.dark,
      primary: AppColors.goldBright,
      onPrimary: AppColors.emeraldDeep,
      primaryContainer: AppColors.emeraldMedium,
      onPrimaryContainer: Color(0xFFE3F5EE),
      secondary: AppColors.goldPrimary,
      onSecondary: AppColors.emeraldDeep,
      secondaryContainer: Color(0xFF332912),
      onSecondaryContainer: AppColors.goldBright,
      tertiary: Color(0xFF47B38E),
      onTertiary: AppColors.emeraldDeep,
      error: Color(0xFFF87171),
      onError: Color(0xFF450A0A),
      surface: AppColors.darkSurface,
      onSurface: AppColors.darkTextPrimary,
      surfaceContainerHighest: AppColors.darkSurfaceVariant,
      onSurfaceVariant: AppColors.darkTextSecondary,
      outline: AppColors.darkBorder,
      outlineVariant: Color(0xFF18362D),
      shadow: Color(0x40000000),
    );

    return _buildTheme(
      colorScheme: colorScheme,
      scaffoldBackground: AppColors.darkBackground,
      cardBorder: AppColors.darkBorder,
    );
  }

  static ThemeData _buildTheme({
    required ColorScheme colorScheme,
    required Color scaffoldBackground,
    required Color cardBorder,
  }) {
    final isDark = colorScheme.brightness == Brightness.dark;
    final baseText = ThemeData(
      brightness: colorScheme.brightness,
      fontFamily: _fontFamily,
    ).textTheme;

    return ThemeData(
      useMaterial3: true,
      brightness: colorScheme.brightness,
      colorScheme: colorScheme,
      fontFamily: _fontFamily,
      scaffoldBackgroundColor: scaffoldBackground,
      textTheme: baseText.apply(
        bodyColor: colorScheme.onSurface,
        displayColor: colorScheme.onSurface,
        fontFamily: _fontFamily,
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: scaffoldBackground,
        foregroundColor: colorScheme.onSurface,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        titleTextStyle: TextStyle(
          fontFamily: _fontFamily,
          fontSize: 21,
          fontWeight: FontWeight.w800,
          color: colorScheme.onSurface,
        ),
      ),
      cardTheme: CardThemeData(
        color: colorScheme.surface,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: BorderSide(color: cardBorder, width: 1),
        ),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: colorScheme.surface,
        indicatorColor: isDark
            ? AppColors.emeraldMedium
            : const Color(0xFFD6EDE4),
        surfaceTintColor: Colors.transparent,
        height: 70,
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return TextStyle(
            fontFamily: _fontFamily,
            fontSize: 12,
            fontWeight: selected ? FontWeight.w800 : FontWeight.w500,
            color: selected
                ? (isDark ? AppColors.goldBright : AppColors.emeraldPrimary)
                : colorScheme.onSurfaceVariant,
          );
        }),
        iconTheme: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return IconThemeData(
            size: 24,
            color: selected
                ? (isDark ? AppColors.goldBright : AppColors.emeraldPrimary)
                : colorScheme.onSurfaceVariant,
          );
        }),
      ),
      dividerTheme: DividerThemeData(
        color: cardBorder,
        thickness: 1,
        space: 1,
      ),
      iconButtonTheme: IconButtonThemeData(
        style: IconButton.styleFrom(
          minimumSize: const Size(48, 48),
        ),
      ),
    );
  }
}
