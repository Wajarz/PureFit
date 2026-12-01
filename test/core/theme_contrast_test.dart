import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:purefit/core/theme/app_theme.dart';
import 'package:purefit/features/food_scanner/presentation/food_scan_screen.dart';

double _contrast(Color a, Color b) {
  final la = a.computeLuminance() + 0.05;
  final lb = b.computeLuminance() + 0.05;
  return la > lb ? la / lb : lb / la;
}

void main() {
  for (final (name, theme, palette) in [
    ('terang', AppTheme.light(), AppPalette.light),
    ('gelap', AppTheme.dark(), AppPalette.dark),
  ]) {
    final s = theme.colorScheme;
    final backgrounds = {
      'latar': theme.scaffoldBackgroundColor,
      'kartu': theme.cardTheme.color!,
    };

    test('Mode $name: teks terbaca (>= 4,5:1) di latar dan kartu', () {
      final texts = {
        'onSurface': s.onSurface,
        'onSurfaceVariant': s.onSurfaceVariant,
        'primary': s.primary,
        'error': s.error,
        'protein': palette.protein,
        'carbs': palette.carbs,
        'fat': palette.fat,
        'water': palette.water,
        'burn': palette.burn,
      };
      for (final MapEntry(key: bg, value: bgColor) in backgrounds.entries) {
        for (final MapEntry(key: text, value: color) in texts.entries) {
          expect(_contrast(color, bgColor), greaterThanOrEqualTo(4.5), reason: '$text di $bg');
        }
      }
      expect(_contrast(s.onPrimary, s.primary), greaterThanOrEqualTo(4.5));
      expect(_contrast(s.onPrimaryContainer, s.primaryContainer), greaterThanOrEqualTo(4.5));
      expect(_contrast(s.onInverseSurface, s.inverseSurface), greaterThanOrEqualTo(4.5));
    });

    test('Mode $name: teks terbaca (>= 4,5:1) di ubin kunyit', () {
      final tiles = {
        'hero': (palette.hero, palette.onHero),
        'angka hero': (palette.hero, palette.heroNumber),
        'karbo': (palette.carbsTile, palette.onCarbsTile),
        'Pindai': (AppPalette.kunyit, AppPalette.ink),
      };
      for (final MapEntry(key: tile, value: (color, ink)) in tiles.entries) {
        expect(_contrast(ink, color), greaterThanOrEqualTo(4.5), reason: tile);
      }
      for (final text in [s.onSurface, s.onSurfaceVariant, s.onPrimaryContainer, s.primary]) {
        expect(_contrast(text, s.primaryContainer), greaterThanOrEqualTo(4.5));
      }
    });

    test('Mode $name: garis tepi input terlihat (>= 3:1)', () {
      for (final MapEntry(key: bg, value: bgColor) in backgrounds.entries) {
        expect(_contrast(s.outline, bgColor), greaterThanOrEqualTo(3), reason: 'outline di $bg');
      }
    });
  }

  test('Label putih di foto hasil pindai terbaca (>= 4,5:1)', () {
    for (final color in scanColors) {
      expect(_contrast(Colors.white, color), greaterThanOrEqualTo(4.5), reason: '$color');
    }
  });
}
