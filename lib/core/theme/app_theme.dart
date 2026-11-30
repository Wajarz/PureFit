import 'package:flutter/cupertino.dart' show CupertinoPageTransitionsBuilder;
import 'package:flutter/material.dart';

/// Warna data PureFit (makro, air, olahraga). Beda per mode agar teksnya tetap
/// terbaca (kontras >= 4,5:1, diuji di test/core/theme_contrast_test.dart).
class AppPalette {
  final Color protein;
  final Color carbs;
  final Color fat;
  final Color water;
  final Color burn;

  const AppPalette._({
    required this.protein,
    required this.carbs,
    required this.fat,
    required this.water,
    required this.burn,
  });

  static const light = AppPalette._(
    protein: Color(0xFF2563EB),
    carbs: Color(0xFFB93A0A),
    fat: Color(0xFF8A5A00),
    water: Color(0xFF0369A1),
    burn: Color(0xFFB93A0A),
  );

  static const dark = AppPalette._(
    protein: Color(0xFF93C5FD),
    carbs: Color(0xFFFDBA74),
    fat: Color(0xFFFDE68A),
    water: Color(0xFF7DD3FC),
    burn: Color(0xFFFDBA74),
  );
}

extension AppPaletteContext on BuildContext {
  AppPalette get palette =>
      Theme.of(this).brightness == Brightness.dark ? AppPalette.dark : AppPalette.light;
}

/// Tema PureFit: "Malam" (gelap, F1) dan "Fajar" (terang, F6).
class AppTheme {
  const AppTheme._();

  static const _font = 'Rubik';

  static ThemeData light() {
    final scheme = ColorScheme.fromSeed(
      seedColor: const Color(0xFF4338CA),
      brightness: Brightness.light,
    ).copyWith(
      primary: const Color(0xFF4338CA),
      onPrimary: Colors.white,
      primaryContainer: const Color(0xFFE0E3FA),
      onPrimaryContainer: const Color(0xFF312E81),
      secondaryContainer: const Color(0xFFE0E3FA),
      onSecondaryContainer: const Color(0xFF312E81),
      tertiary: AppPalette.light.carbs,
      onTertiary: Colors.white,
      surface: Colors.white,
      onSurface: const Color(0xFF1B2140),
      onSurfaceVariant: const Color(0xFF565E7D),
      surfaceContainerLowest: Colors.white,
      surfaceContainerLow: const Color(0xFFF7F8FD),
      surfaceContainer: const Color(0xFFEDEFF8),
      surfaceContainerHigh: const Color(0xFFE5E8F4),
      surfaceContainerHighest: const Color(0xFFDFE2F2),
      outline: const Color(0xFF7E86A6),
      outlineVariant: const Color(0xFFDFE2F2),
    );
    return _base(scheme, background: const Color(0xFFF2F3FB), card: Colors.white);
  }

  static ThemeData dark() {
    const card = Color(0xFF192134);
    final scheme = ColorScheme.fromSeed(
      seedColor: const Color(0xFF4338CA),
      brightness: Brightness.dark,
    ).copyWith(
      primary: const Color(0xFFA5B4FC),
      onPrimary: const Color(0xFF1E1B4B),
      primaryContainer: const Color(0xFF2B3763),
      onPrimaryContainer: const Color(0xFFE0E7FF),
      secondaryContainer: const Color(0xFF2B3763),
      onSecondaryContainer: const Color(0xFFE0E7FF),
      tertiary: AppPalette.dark.carbs,
      onTertiary: const Color(0xFF431407),
      surface: const Color(0xFF0F172A),
      onSurface: const Color(0xFFE8ECF6),
      onSurfaceVariant: const Color(0xFFA9B4CC),
      surfaceContainerLowest: const Color(0xFF0B1120),
      surfaceContainerLow: const Color(0xFF202B45),
      surfaceContainer: const Color(0xFF1E2740),
      surfaceContainerHigh: const Color(0xFF26324D),
      surfaceContainerHighest: const Color(0xFF2C3957),
      outline: const Color(0xFF7483A8),
      outlineVariant: const Color(0xFF2A3550),
    );
    return _base(scheme, background: const Color(0xFF0F172A), card: card);
  }

  static TextTheme _textTheme(TextTheme base, ColorScheme scheme) {
    // Warna & font dulu, baru penyesuaian: .apply() sesudahnya menimpa warna bodySmall.
    base = base.apply(
      fontFamily: _font,
      bodyColor: scheme.onSurface,
      displayColor: scheme.onSurface,
    );
    return base.copyWith(
          displayMedium: base.displayMedium?.copyWith(
            fontSize: 44,
            fontWeight: FontWeight.w500,
            letterSpacing: -1,
          ),
          displaySmall: base.displaySmall?.copyWith(
            fontWeight: FontWeight.w500,
            letterSpacing: -1,
          ),
          headlineMedium: base.headlineMedium?.copyWith(
            fontWeight: FontWeight.w500,
            letterSpacing: -0.8,
          ),
          headlineSmall: base.headlineSmall?.copyWith(
            fontWeight: FontWeight.w500,
            letterSpacing: -0.5,
          ),
          titleLarge: base.titleLarge?.copyWith(
            fontWeight: FontWeight.w500,
            letterSpacing: -0.3,
          ),
          titleMedium: base.titleMedium?.copyWith(fontWeight: FontWeight.w500),
          titleSmall: base.titleSmall?.copyWith(fontWeight: FontWeight.w500),
          bodyLarge: base.bodyLarge?.copyWith(height: 1.45),
          bodyMedium: base.bodyMedium?.copyWith(height: 1.45),
          bodySmall: base.bodySmall?.copyWith(
            height: 1.4,
            color: scheme.onSurfaceVariant,
          ),
          labelLarge: base.labelLarge?.copyWith(fontWeight: FontWeight.w500),
        );
  }

  static ThemeData _base(ColorScheme scheme, {required Color background, required Color card}) {
    final isDark = scheme.brightness == Brightness.dark;
    final baseTypography = isDark
        ? Typography.material2021().white
        : Typography.material2021().black;
    final textTheme = _textTheme(baseTypography, scheme);
    final fieldColor = isDark ? scheme.surfaceContainer : Colors.white;
    final fieldBorder = OutlineInputBorder(
      borderRadius: BorderRadius.circular(14),
      borderSide: BorderSide(color: scheme.outline),
    );

    return ThemeData(
      useMaterial3: true,
      fontFamily: _font,
      colorScheme: scheme,
      textTheme: textTheme,
      scaffoldBackgroundColor: background,
      splashFactory: InkSparkle.splashFactory,
      visualDensity: VisualDensity.standard,
      pageTransitionsTheme: const PageTransitionsTheme(
        builders: {
          TargetPlatform.android: FadeForwardsPageTransitionsBuilder(),
          TargetPlatform.iOS: CupertinoPageTransitionsBuilder(),
        },
      ),
      appBarTheme: AppBarThemeData(
        backgroundColor: background,
        surfaceTintColor: Colors.transparent,
        scrolledUnderElevation: 0,
        elevation: 0,
        centerTitle: false,
        titleTextStyle: textTheme.titleLarge?.copyWith(fontSize: 21),
      ),
      cardTheme: CardThemeData(
        elevation: 0,
        color: card,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
        ),
        margin: EdgeInsets.zero,
      ),
      navigationBarTheme: NavigationBarThemeData(
        height: 80,
        elevation: 0,
        backgroundColor: background,
        surfaceTintColor: Colors.transparent,
        indicatorColor: Colors.transparent,
        labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return TextStyle(
            fontSize: 11,
            fontWeight: selected ? FontWeight.w500 : FontWeight.w500,
            color: selected ? scheme.primary : scheme.onSurfaceVariant,
          );
        }),
        iconTheme: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return IconThemeData(
            color: selected ? scheme.primary : scheme.onSurfaceVariant,
            size: 24,
          );
        }),
      ),
      inputDecorationTheme: InputDecorationThemeData(
        filled: true,
        fillColor: fieldColor,
        hintStyle: TextStyle(color: scheme.onSurfaceVariant),
        prefixIconColor: scheme.onSurfaceVariant,
        suffixIconColor: scheme.onSurfaceVariant,
        border: fieldBorder,
        enabledBorder: fieldBorder,
        focusedBorder: fieldBorder.copyWith(borderSide: BorderSide(color: scheme.primary, width: 2)),
        errorBorder: fieldBorder.copyWith(borderSide: BorderSide(color: scheme.error)),
        focusedErrorBorder: fieldBorder.copyWith(borderSide: BorderSide(color: scheme.error, width: 2)),
        contentPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size(64, 54),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 14),
          textStyle: const TextStyle(fontFamily: _font, fontWeight: FontWeight.w500, fontSize: 15),
        ),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          elevation: 0,
          minimumSize: const Size(64, 52),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
          textStyle: const TextStyle(fontFamily: _font, fontWeight: FontWeight.w500),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(64, 52),
          side: BorderSide(color: scheme.outline),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
          textStyle: const TextStyle(fontFamily: _font, fontWeight: FontWeight.w500),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          textStyle: const TextStyle(fontFamily: _font, fontWeight: FontWeight.w500),
        ),
      ),
      chipTheme: ChipThemeData(
        shape: const StadiumBorder(),
        side: BorderSide(color: scheme.outline),
        backgroundColor: card,
        selectedColor: scheme.primaryContainer,
        labelStyle: TextStyle(
          fontFamily: _font,
          color: scheme.onSurface,
          fontWeight: FontWeight.w500,
          fontSize: 13,
        ),
        secondaryLabelStyle: TextStyle(
          fontFamily: _font,
          color: scheme.onPrimaryContainer,
          fontWeight: FontWeight.w500,
        ),
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: card,
        surfaceTintColor: Colors.transparent,
        showDragHandle: true,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: card,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      ),
      listTileTheme: ListTileThemeData(
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        iconColor: scheme.onSurfaceVariant,
      ),
      dividerTheme: DividerThemeData(
        color: scheme.outlineVariant,
        thickness: 1,
        space: 1,
      ),
      sliderTheme: SliderThemeData(
        trackHeight: 6,
        activeTrackColor: scheme.primary,
        inactiveTrackColor: scheme.primary.withValues(alpha: 0.15),
        thumbColor: scheme.primary,
        overlayColor: scheme.primary.withValues(alpha: 0.12),
      ),
      progressIndicatorTheme: ProgressIndicatorThemeData(
        color: scheme.primary,
        linearTrackColor: scheme.primary.withValues(alpha: 0.12),
        circularTrackColor: scheme.primary.withValues(alpha: 0.12),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: scheme.inverseSurface,
        contentTextStyle: textTheme.bodyMedium?.copyWith(color: scheme.onInverseSurface),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
      floatingActionButtonTheme: FloatingActionButtonThemeData(
        backgroundColor: scheme.primary,
        foregroundColor: scheme.onPrimary,
        elevation: 2,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      ),
    );
  }
}
