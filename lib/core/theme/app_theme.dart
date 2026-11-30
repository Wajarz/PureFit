import 'package:flutter/cupertino.dart' show CupertinoPageTransitionsBuilder;
import 'package:flutter/material.dart';

/// Warna data PureFit (makro, air, olahraga) + ubin pastelnya. Beda per mode agar
/// teksnya tetap terbaca (kontras >= 4,5:1, diuji di test/core/theme_contrast_test.dart).
class AppPalette {
  final Color protein;
  final Color carbs;
  final Color fat;
  final Color water;
  final Color burn;
  final Color proteinTile;
  final Color carbsTile;
  final Color fatTile;

  const AppPalette._({
    required this.protein,
    required this.carbs,
    required this.fat,
    required this.water,
    required this.burn,
    required this.proteinTile,
    required this.carbsTile,
    required this.fatTile,
  });

  /// Hijau limau tombol Pindai, sama di kedua mode; isinya selalu [ink].
  static const lime = Color(0xFFA9DD38);
  static const ink = Color(0xFF121A12);

  static const light = AppPalette._(
    protein: Color(0xFF3B7409),
    carbs: Color(0xFF1B6488),
    fat: Color(0xFFA84A08),
    water: Color(0xFF0E6F8A),
    burn: Color(0xFFB83A0B),
    proteinTile: Color(0xFFD8F3A0),
    carbsTile: Color(0xFFD9EBF4),
    fatTile: Color(0xFFFDE6CB),
  );

  static const dark = AppPalette._(
    protein: Color(0xFFB7E56A),
    carbs: Color(0xFF8CC9E8),
    fat: Color(0xFFF5B77A),
    water: Color(0xFF7FD3E6),
    burn: Color(0xFFF9A678),
    proteinTile: Color(0xFF2F3F18),
    carbsTile: Color(0xFF1B3440),
    fatTile: Color(0xFF40301C),
  );
}

extension AppPaletteContext on BuildContext {
  AppPalette get palette =>
      Theme.of(this).brightness == Brightness.dark ? AppPalette.dark : AppPalette.light;
}

/// Tema PureFit "Segar": latar terang, blok limau, tombol hitam bulat, ubin pastel.
class AppTheme {
  const AppTheme._();

  static const _font = 'Rubik';

  static ThemeData light() {
    final scheme = ColorScheme.fromSeed(
      seedColor: AppPalette.lime,
      brightness: Brightness.light,
    ).copyWith(
      primary: AppPalette.ink,
      onPrimary: Colors.white,
      primaryContainer: const Color(0xFFD8F3A0),
      onPrimaryContainer: const Color(0xFF17230C),
      secondaryContainer: const Color(0xFFD8F3A0),
      onSecondaryContainer: const Color(0xFF17230C),
      tertiary: AppPalette.light.fat,
      onTertiary: Colors.white,
      surface: Colors.white,
      onSurface: AppPalette.ink,
      onSurfaceVariant: const Color(0xFF515C50),
      surfaceContainerLowest: Colors.white,
      surfaceContainerLow: const Color(0xFFF7F8F6),
      surfaceContainer: const Color(0xFFEFF1ED),
      surfaceContainerHigh: const Color(0xFFE8EBE5),
      surfaceContainerHighest: const Color(0xFFE1E5DE),
      outline: const Color(0xFF7B8579),
      outlineVariant: const Color(0xFFE1E5DE),
    );
    return _base(scheme, background: const Color(0xFFF4F5F3), card: Colors.white);
  }

  static ThemeData dark() {
    const card = Color(0xFF191F17);
    final scheme = ColorScheme.fromSeed(
      seedColor: AppPalette.lime,
      brightness: Brightness.dark,
    ).copyWith(
      primary: const Color(0xFFC4EE72),
      onPrimary: const Color(0xFF17230C),
      primaryContainer: const Color(0xFF2F3F18),
      onPrimaryContainer: const Color(0xFFE2F8BB),
      secondaryContainer: const Color(0xFF2F3F18),
      onSecondaryContainer: const Color(0xFFE2F8BB),
      tertiary: AppPalette.dark.fat,
      onTertiary: const Color(0xFF3B1C02),
      surface: const Color(0xFF0E120D),
      onSurface: const Color(0xFFEEF3EA),
      onSurfaceVariant: const Color(0xFFADB8A8),
      surfaceContainerLowest: const Color(0xFF0A0D09),
      surfaceContainerLow: const Color(0xFF212820),
      surfaceContainer: const Color(0xFF1F261D),
      surfaceContainerHigh: const Color(0xFF293126),
      surfaceContainerHighest: const Color(0xFF323B2E),
      outline: const Color(0xFF7A8773),
      outlineVariant: const Color(0xFF2B3427),
    );
    return _base(scheme, background: const Color(0xFF0E120D), card: card);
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
            fontSize: 28,
            height: 1.2,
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
      borderRadius: BorderRadius.circular(18),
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
          borderRadius: BorderRadius.circular(24),
        ),
        margin: EdgeInsets.zero,
      ),
      navigationBarTheme: NavigationBarThemeData(
        height: 80,
        elevation: 0,
        backgroundColor: card,
        surfaceTintColor: Colors.transparent,
        indicatorColor: scheme.primaryContainer,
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
            color: selected ? scheme.onPrimaryContainer : scheme.onSurfaceVariant,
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
          minimumSize: const Size(64, 56),
          shape: const StadiumBorder(),
          padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 14),
          textStyle: const TextStyle(fontFamily: _font, fontWeight: FontWeight.w500, fontSize: 15),
        ),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          elevation: 0,
          minimumSize: const Size(64, 52),
          shape: const StadiumBorder(),
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
          textStyle: const TextStyle(fontFamily: _font, fontWeight: FontWeight.w500),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(64, 52),
          side: BorderSide(color: scheme.outline),
          shape: const StadiumBorder(),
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
        shape: const StadiumBorder(),
      ),
    );
  }
}
