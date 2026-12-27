import 'package:material_ui/material_ui.dart';

/// Semantic tokens extending Flutter's ThemeData for consistent Light/Dark parity.
class AppTokens extends ThemeExtension<AppTokens> {
  const AppTokens({
    required this.accent,
    required this.onAccent,
    required this.accentSoft,
    required this.mutedSurface,
    required this.mutedText,
    required this.cardBorder,
    required this.success,
    required this.warning,
    required this.danger,
  });

  final Color accent;
  final Color onAccent;
  final Color accentSoft;
  final Color mutedSurface;
  final Color mutedText;
  final Color cardBorder;
  final Color success;
  final Color warning;
  final Color danger;

  static const light = AppTokens(
    accent: Color(0xFF0F766E),
    onAccent: Color(0xFFFFFFFF),
    accentSoft: Color(0xFFCCFBF1),
    mutedSurface: Color(0xFFF4F4F5),
    mutedText: Color(0xFF52525B),
    cardBorder: Color(0xFFE4E4E7),
    success: Color(0xFF15803D),
    warning: Color(0xFFB45309),
    danger: Color(0xFFDC2626),
  );

  static const dark = AppTokens(
    accent: Color(0xFF2DD4BF),
    onAccent: Color(0xFF042F2E),
    accentSoft: Color(0xFF134E4A),
    mutedSurface: Color(0xFF1C1C20),
    mutedText: Color(0xFFA1A1AA),
    cardBorder: Color(0xFF27272A),
    success: Color(0xFF4ADE80),
    warning: Color(0xFFFBBF24),
    danger: Color(0xFFF87171),
  );

  @override
  AppTokens copyWith({
    Color? accent,
    Color? onAccent,
    Color? accentSoft,
    Color? mutedSurface,
    Color? mutedText,
    Color? cardBorder,
    Color? success,
    Color? warning,
    Color? danger,
  }) {
    return AppTokens(
      accent: accent ?? this.accent,
      onAccent: onAccent ?? this.onAccent,
      accentSoft: accentSoft ?? this.accentSoft,
      mutedSurface: mutedSurface ?? this.mutedSurface,
      mutedText: mutedText ?? this.mutedText,
      cardBorder: cardBorder ?? this.cardBorder,
      success: success ?? this.success,
      warning: warning ?? this.warning,
      danger: danger ?? this.danger,
    );
  }

  @override
  AppTokens lerp(ThemeExtension<AppTokens>? other, double t) {
    if (other is! AppTokens) return this;
    return AppTokens(
      accent: Color.lerp(accent, other.accent, t)!,
      onAccent: Color.lerp(onAccent, other.onAccent, t)!,
      accentSoft: Color.lerp(accentSoft, other.accentSoft, t)!,
      mutedSurface: Color.lerp(mutedSurface, other.mutedSurface, t)!,
      mutedText: Color.lerp(mutedText, other.mutedText, t)!,
      cardBorder: Color.lerp(cardBorder, other.cardBorder, t)!,
      success: Color.lerp(success, other.success, t)!,
      warning: Color.lerp(warning, other.warning, t)!,
      danger: Color.lerp(danger, other.danger, t)!,
    );
  }
}

extension AppTokensContext on BuildContext {
  AppTokens get tokens => Theme.of(this).extension<AppTokens>() ?? AppTokens.light;
  ColorScheme get colors => Theme.of(this).colorScheme;
  TextTheme get textStyles => Theme.of(this).textTheme;
  bool get isDarkMode => Theme.of(this).brightness == Brightness.dark;
}

/// Design system grounded in ui-ux-pro-max Gallery Light & Studio Dark palettes
/// with a high-contrast teal utility accent for metadata/location affordances.
abstract final class AppTheme {
  static const double radiusSm = 8;
  static const double radiusMd = 12;
  static const double radiusLg = 16;

  static const double space1 = 4;
  static const double space2 = 8;
  static const double space3 = 12;
  static const double space4 = 16;
  static const double space5 = 20;
  static const double space6 = 24;
  static const double space8 = 32;

  static ThemeData light() {
    const scheme = ColorScheme(
      brightness: Brightness.light,
      primary: Color(0xFF18181B),
      onPrimary: Color(0xFFFFFFFF),
      secondary: Color(0xFF0F766E),
      onSecondary: Color(0xFFFFFFFF),
      tertiary: Color(0xFF27272A),
      onTertiary: Color(0xFFFFFFFF),
      error: Color(0xFFDC2626),
      onError: Color(0xFFFFFFFF),
      surface: Color(0xFFFFFFFF),
      onSurface: Color(0xFF09090B),
      surfaceContainerLowest: Color(0xFFFFFFFF),
      surfaceContainerLow: Color(0xFFFAFAFA),
      surfaceContainer: Color(0xFFF4F4F5),
      surfaceContainerHigh: Color(0xFFECECEE),
      surfaceContainerHighest: Color(0xFFE4E4E7),
      onSurfaceVariant: Color(0xFF52525B),
      outline: Color(0xFFD4D4D8),
      outlineVariant: Color(0xFFE4E4E7),
    );
    return _buildTheme(scheme, AppTokens.light, const Color(0xFFFAFAFA));
  }

  static ThemeData dark() {
    const scheme = ColorScheme(
      brightness: Brightness.dark,
      primary: Color(0xFFFAFAFA),
      onPrimary: Color(0xFF09090B),
      secondary: Color(0xFF2DD4BF),
      onSecondary: Color(0xFF042F2E),
      tertiary: Color(0xFFD4D4D8),
      onTertiary: Color(0xFF18181B),
      error: Color(0xFFF87171),
      onError: Color(0xFF450A0A),
      surface: Color(0xFF141416),
      onSurface: Color(0xFFFAFAFA),
      surfaceContainerLowest: Color(0xFF09090B),
      surfaceContainerLow: Color(0xFF111113),
      surfaceContainer: Color(0xFF1C1C20),
      surfaceContainerHigh: Color(0xFF232328),
      surfaceContainerHighest: Color(0xFF2B2B31),
      onSurfaceVariant: Color(0xFFA1A1AA),
      outline: Color(0xFF3F3F46),
      outlineVariant: Color(0xFF27272A),
    );
    return _buildTheme(scheme, AppTokens.dark, const Color(0xFF09090B));
  }

  static ThemeData _buildTheme(
    ColorScheme scheme,
    AppTokens tokens,
    Color scaffoldBg,
  ) {
    final baseText = scheme.brightness == Brightness.dark
        ? Typography.material2021().white
        : Typography.material2021().black;

    final textTheme = baseText.copyWith(
      headlineSmall: baseText.headlineSmall?.copyWith(
        fontWeight: FontWeight.w700,
        letterSpacing: -0.4,
        color: scheme.onSurface,
      ),
      titleLarge: baseText.titleLarge?.copyWith(
        fontWeight: FontWeight.w700,
        letterSpacing: -0.3,
        color: scheme.onSurface,
      ),
      titleMedium: baseText.titleMedium?.copyWith(
        fontWeight: FontWeight.w600,
        letterSpacing: -0.15,
        color: scheme.onSurface,
      ),
      titleSmall: baseText.titleSmall?.copyWith(
        fontWeight: FontWeight.w600,
        color: scheme.onSurface,
      ),
      bodyLarge: baseText.bodyLarge?.copyWith(
        height: 1.45,
        color: scheme.onSurface,
      ),
      bodyMedium: baseText.bodyMedium?.copyWith(
        height: 1.45,
        color: scheme.onSurface,
      ),
      bodySmall: baseText.bodySmall?.copyWith(
        height: 1.35,
        color: tokens.mutedText,
      ),
      labelLarge: baseText.labelLarge?.copyWith(
        fontWeight: FontWeight.w600,
      ),
      labelMedium: baseText.labelMedium?.copyWith(
        fontWeight: FontWeight.w600,
      ),
      labelSmall: baseText.labelSmall?.copyWith(
        fontWeight: FontWeight.w500,
        letterSpacing: 0.2,
      ),
    );

    return ThemeData(
      useMaterial3: true,
      brightness: scheme.brightness,
      colorScheme: scheme,
      scaffoldBackgroundColor: scaffoldBg,
      textTheme: textTheme,
      extensions: [tokens],
      appBarTheme: AppBarTheme(
        backgroundColor: scaffoldBg,
        foregroundColor: scheme.onSurface,
        elevation: 0,
        scrolledUnderElevation: 0,
        surfaceTintColor: Colors.transparent,
        centerTitle: false,
      ),
      cardTheme: CardThemeData(
        color: scheme.surface,
        elevation: 0,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(radiusLg),
          side: BorderSide(color: tokens.cardBorder),
        ),
        margin: EdgeInsets.zero,
      ),
      dividerTheme: DividerThemeData(
        color: tokens.cardBorder,
        thickness: 1,
        space: 1,
      ),
      chipTheme: ChipThemeData(
        backgroundColor: scheme.surface,
        selectedColor: scheme.primary,
        side: BorderSide(color: tokens.cardBorder),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(999),
        ),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        labelStyle: textTheme.labelMedium?.copyWith(color: scheme.onSurface),
        secondaryLabelStyle: textTheme.labelMedium?.copyWith(
          color: scheme.onPrimary,
        ),
        checkmarkColor: scheme.onPrimary,
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: tokens.mutedSurface,
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(radiusMd),
          borderSide: BorderSide(color: tokens.cardBorder),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(radiusMd),
          borderSide: BorderSide(color: tokens.cardBorder),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(radiusMd),
          borderSide: BorderSide(color: tokens.accent, width: 1.5),
        ),
        hintStyle: textTheme.bodyMedium?.copyWith(color: tokens.mutedText),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: scheme.surface,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        indicatorColor: tokens.accentSoft,
        iconTheme: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return IconThemeData(color: tokens.accent, size: 22);
          }
          return IconThemeData(color: tokens.mutedText, size: 22);
        }),
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return textTheme.labelSmall?.copyWith(
              color: scheme.onSurface,
              fontWeight: FontWeight.w700,
            );
          }
          return textTheme.labelSmall?.copyWith(
            color: tokens.mutedText,
            fontWeight: FontWeight.w500,
          );
        }),
      ),
      navigationRailTheme: NavigationRailThemeData(
        backgroundColor: scheme.surface,
        indicatorColor: tokens.accentSoft,
        selectedIconTheme: IconThemeData(color: tokens.accent, size: 22),
        unselectedIconTheme: IconThemeData(color: tokens.mutedText, size: 22),
        selectedLabelTextStyle: textTheme.labelSmall?.copyWith(
          color: scheme.onSurface,
          fontWeight: FontWeight.w700,
        ),
        unselectedLabelTextStyle: textTheme.labelSmall?.copyWith(
          color: tokens.mutedText,
          fontWeight: FontWeight.w500,
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size(48, 44),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(radiusMd),
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(48, 44),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          side: BorderSide(color: tokens.cardBorder),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(radiusMd),
          ),
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(radiusMd),
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: scheme.surface,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(radiusLg),
          side: BorderSide(color: tokens.cardBorder),
        ),
      ),
    );
  }
}

/// Monospace style helper for filenames, coordinates, timestamps, and EXIF tags.
TextStyle monoStyle(BuildContext context, {double fontSize = 12, FontWeight weight = FontWeight.w500, Color? color}) {
  return TextStyle(
    fontFamily: 'monospace',
    fontSize: fontSize,
    fontWeight: weight,
    color: color ?? context.colors.onSurface,
    height: 1.35,
  );
}
