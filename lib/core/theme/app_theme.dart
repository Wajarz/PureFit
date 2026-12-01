import 'package:flutter/cupertino.dart' show CupertinoPageTransitionsBuilder;
import 'package:flutter/material.dart';

/// Warna data PureFit (makro, air, olahraga) + ubin utamanya. Beda per mode agar
/// teksnya tetap terbaca (kontras >= 4,5:1, diuji di test/core/theme_contrast_test.dart).
class AppPalette {
  final Color protein;
  final Color carbs;
  final Color fat;
  final Color water;
  final Color burn;

  // Ubin berwarna; isinya dibungkus [TileTheme] dengan warna on… pasangannya.
  final Color hero;
  final Color onHero;

  /// Angka besar di ubin [hero].
  final Color heroNumber;
  final Color carbsTile;
  final Color onCarbsTile;

  const AppPalette._({
    required this.protein,
    required this.carbs,
    required this.fat,
    required this.water,
    required this.burn,
    required this.hero,
    required this.onHero,
    required this.heroNumber,
    required this.carbsTile,
    required this.onCarbsTile,
  });

  /// Kuning kunyit tombol Pindai, sama di kedua mode; isinya selalu [ink].
  static const kunyit = Color(0xFFF2B31B);
  static const ink = Color(0xFF33130A);

  static const light = AppPalette._(
    protein: Color(0xFF2E6B3A),
    carbs: Color(0xFF865700),
    fat: Color(0xFFB62A12),
    water: Color(0xFF0E677F),
    burn: Color(0xFFA83E08),
    hero: kunyit,
    onHero: ink,
    heroNumber: ink,
    carbsTile: Color(0xFFFBE2A0),
    onCarbsTile: ink,
  );

  static const dark = AppPalette._(
    protein: Color(0xFF8CCB7A),
    carbs: Color(0xFFFFC93C),
    fat: Color(0xFFFF8466),
    water: Color(0xFF7FD3E6),
    burn: Color(0xFFF9A678),
    hero: Color(0xFF45290A),
    onHero: Color(0xFFFFF3DC),
    heroNumber: Color(0xFFFFC93C),
    carbsTile: Color(0xFF47350F),
    onCarbsTile: Color(0xFFFFE7A8),
  );
}

extension AppPaletteContext on BuildContext {
  AppPalette get palette =>
      Theme.of(this).brightness == Brightness.dark ? AppPalette.dark : AppPalette.light;
}

/// Tema PureFit "Kunyit": foto hangat dan angka besar di atas krem (terang)
/// atau cokelat kopi (gelap), dengan susunan yang sama.
class AppTheme {
  const AppTheme._();

  static const _font = 'Rubik';

  /// Judul dan angka besar: Gelasio tebal dengan angka sejajar (bukan gaya lama).
  static const display = TextStyle(
    fontFamily: 'Gelasio',
    fontWeight: FontWeight.w700,
    fontFeatures: [FontFeature.liningFigures()],
  );

  static ThemeData light() {
    const background = Color(0xFFFFF6E4);
    final scheme = ColorScheme.fromSeed(
      seedColor: AppPalette.kunyit,
      brightness: Brightness.light,
    ).copyWith(
      primary: const Color(0xFFB62A12),
      onPrimary: Colors.white,
      primaryContainer: AppPalette.light.carbsTile,
      onPrimaryContainer: AppPalette.ink,
      secondaryContainer: AppPalette.light.carbsTile,
      onSecondaryContainer: AppPalette.ink,
      tertiary: AppPalette.light.carbs, // beda dari primary: garis Prediksi di grafik berat
      onTertiary: Colors.white,
      surface: Colors.white,
      onSurface: AppPalette.ink,
      onSurfaceVariant: const Color(0xFF6E4F44),
      surfaceContainerLowest: Colors.white,
      surfaceContainerLow: const Color(0xFFFFFAF0),
      surfaceContainer: const Color(0xFFFBF1DE),
      surfaceContainerHigh: const Color(0xFFF6EAD3),
      surfaceContainerHighest: const Color(0xFFF0E2C8),
      outline: const Color(0xFF937468),
      outlineVariant: const Color(0xFFEBDDC6),
    );
    return _base(scheme, background: background, card: Colors.white, nav: background);
  }

  static ThemeData dark() {
    const background = Color(0xFF1C0F0A);
    final scheme = ColorScheme.fromSeed(
      seedColor: AppPalette.kunyit,
      brightness: Brightness.dark,
    ).copyWith(
      primary: AppPalette.kunyit,
      onPrimary: AppPalette.ink,
      primaryContainer: AppPalette.dark.carbsTile,
      onPrimaryContainer: AppPalette.dark.onCarbsTile,
      secondaryContainer: AppPalette.dark.carbsTile,
      onSecondaryContainer: AppPalette.dark.onCarbsTile,
      tertiary: AppPalette.dark.fat,
      onTertiary: const Color(0xFF3B1206),
      surface: background,
      onSurface: const Color(0xFFFFF3DC),
      onSurfaceVariant: const Color(0xFFD0B4A0),
      surfaceContainerLowest: const Color(0xFF160B07),
      surfaceContainerLow: const Color(0xFF331F16),
      surfaceContainer: const Color(0xFF352118),
      surfaceContainerHigh: const Color(0xFF40291E),
      surfaceContainerHighest: const Color(0xFF4A3125),
      outline: const Color(0xFF9A7B69),
      outlineVariant: const Color(0xFF40261B),
    );
    return _base(
      scheme,
      background: background,
      card: const Color(0xFF2B1911),
      nav: const Color(0xFF26150E),
    );
  }

  static TextTheme _textTheme(TextTheme base, ColorScheme scheme) {
    // Warna & font dulu, baru penyesuaian: .apply() sesudahnya menimpa warna bodySmall.
    base = base.apply(
      fontFamily: _font,
      bodyColor: scheme.onSurface,
      displayColor: scheme.onSurface,
    );
    TextStyle? serif(TextStyle? style, {double? size, double? height}) => style
        ?.merge(display)
        .copyWith(fontSize: size, height: height, letterSpacing: -0.3);
    return base.copyWith(
          displayLarge: serif(base.displayLarge),
          displayMedium: serif(base.displayMedium, size: 44),
          displaySmall: serif(base.displaySmall),
          headlineMedium: serif(base.headlineMedium, size: 28, height: 1.2),
          headlineSmall: serif(base.headlineSmall),
          titleLarge: serif(base.titleLarge),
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

  static ThemeData _base(ColorScheme scheme, {
    required Color background,
    required Color card,
    required Color nav,
  }) {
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
          borderRadius: BorderRadius.circular(22),
        ),
        margin: EdgeInsets.zero,
      ),
      navigationBarTheme: NavigationBarThemeData(
        height: 80,
        elevation: 0,
        backgroundColor: nav,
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

/// Ubin berwarna: semua teks, ikon, dan kartu di dalamnya memakai [ink] di atas [color].
/// Anaknya cukup memakai Theme.of(context) seperti biasa.
class TileTheme extends StatelessWidget {
  final Color color;
  final Color ink;

  /// Warna penekanan (angka besar, tombol, progres); bawaan sama dengan [ink].
  final Color? accent;
  final Widget child;

  const TileTheme({
    super.key,
    required this.color,
    required this.ink,
    this.accent,
    required this.child,
  });

  /// Ubin utama kunyit.
  static Widget hero(BuildContext context, Widget child) => TileTheme(
    color: context.palette.hero,
    ink: context.palette.onHero,
    accent: context.palette.heroNumber,
    child: child,
  );

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Theme(
      data: theme.copyWith(
        colorScheme: theme.colorScheme.copyWith(
          primaryContainer: color,
          onPrimaryContainer: ink,
          onSurface: ink,
          onSurfaceVariant: ink,
          primary: accent ?? ink,
          onPrimary: color,
        ),
        textTheme: theme.textTheme.apply(bodyColor: ink, displayColor: ink),
        cardTheme: theme.cardTheme.copyWith(color: color),
        iconTheme: theme.iconTheme.copyWith(color: ink),
        progressIndicatorTheme: theme.progressIndicatorTheme.copyWith(color: accent ?? ink),
      ),
      child: DefaultTextStyle.merge(
        style: TextStyle(color: ink),
        child: child,
      ),
    );
  }
}
