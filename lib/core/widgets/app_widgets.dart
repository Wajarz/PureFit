import 'package:flutter/material.dart';
import 'package:purefit/core/theme/app_theme.dart';

/// Logo PureFit: daun di kotak kunyit.
class BrandLogo extends StatelessWidget {
  final double size;

  const BrandLogo({super.key, this.size = 56});

  @override
  Widget build(BuildContext context) => Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          color: AppPalette.kunyit,
          borderRadius: BorderRadius.circular(size * 0.32),
        ),
        child: Icon(Icons.eco_rounded, color: AppPalette.ink, size: size * 0.56),
      );
}

/// Judul bagian dengan aksi opsional di kanan.
class SectionHeader extends StatelessWidget {
  final String title;
  final String? actionLabel;
  final VoidCallback? onAction;

  const SectionHeader({
    super.key,
    required this.title,
    this.actionLabel,
    this.onAction,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        children: [
          Expanded(
            child: Text(
              title,
              style: Theme.of(context).textTheme.titleMedium,
            ),
          ),
          if (actionLabel != null)
            TextButton(onPressed: onAction, child: Text(actionLabel!)),
        ],
      ),
    );
  }
}

/// Tombol utama dengan indikator loading.
class LoadingButton extends StatelessWidget {
  final String label;
  final bool loading;
  final VoidCallback? onPressed;
  final IconData? icon;

  const LoadingButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.loading = false,
    this.icon,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return SizedBox(
      width: double.infinity,
      child: FilledButton(
        onPressed: loading ? null : onPressed,
        child: AnimatedSwitcher(
          duration: const Duration(milliseconds: 200),
          child: loading
              ? SizedBox(
                  key: const ValueKey('loading'),
                  width: 22,
                  height: 22,
                  child: CircularProgressIndicator(
                    strokeWidth: 2.4,
                    color: scheme.onPrimary,
                  ),
                )
              : Row(
                  key: const ValueKey('label'),
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (icon != null) ...[
                      Icon(icon, size: 20),
                      const SizedBox(width: 8),
                    ],
                    Text(label),
                  ],
                ),
        ),
      ),
    );
  }
}

/// Ikon dalam kotak lembut berwarna.
class IconBadge extends StatelessWidget {
  final IconData icon;
  final Color color;
  final double size;

  const IconBadge({
    super.key,
    required this.icon,
    required this.color,
    this.size = 40,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        // Warna utama memakai kotak kunyit muda, dengan ikon gelap.
        color: color == scheme.primary ? scheme.primaryContainer : color.withValues(alpha: 0.13),
        borderRadius: BorderRadius.circular(size * 0.32),
      ),
      child: Icon(
        icon,
        color: color == scheme.primary ? scheme.onPrimaryContainer : color,
        size: size * 0.52,
      ),
    );
  }
}

/// Makro: satu kartu tiga kolom bila ada [progress], atau tiga kartu kecil tanpa target.
class MacroTiles extends StatelessWidget {
  /// Nilai per makro ('protein', 'carbs', 'fat') dalam gram, sudah diformat.
  final Map<String, String> values;

  /// Teks kecil di bawah nilai, misalnya target.
  final Map<String, String>? notes;
  final Map<String, double>? progress;

  const MacroTiles({super.key, required this.values, this.notes, this.progress});

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final text = Theme.of(context).textTheme;
    final single = progress != null;
    final macros = [
      ('protein', 'Protein', palette.protein),
      ('carbs', 'Karbo', palette.carbs),
      ('fat', 'Lemak', palette.fat),
    ];

    // Tinggi baris tetap: ketiga kolom sama tinggi walau teksnya diperkecil.
    Widget fit(String value, TextStyle? style) => SizedBox(
      height: MediaQuery.textScalerOf(context).scale(style?.fontSize ?? 14) * (style?.height ?? 1.3),
      child: FittedBox(
        fit: BoxFit.scaleDown,
        alignment: single ? Alignment.centerLeft : Alignment.center,
        child: Text(value, style: style),
      ),
    );

    Widget column(String key, String label, Color color) {
      final grams = fit(
        '${values[key] ?? '0'} g',
        text.titleLarge?.copyWith(color: single ? null : color),
      );
      return Column(
        crossAxisAlignment: single ? CrossAxisAlignment.start : CrossAxisAlignment.center,
        children: [
          if (single) fit(label, text.bodyMedium),
          grams,
          if (!single) fit(label, text.bodySmall),
          if (single) ...[
            const SizedBox(height: 6),
            SoftProgressBar(value: progress![key] ?? 0, color: color, height: 8),
          ],
          if (notes?[key] != null) ...[const SizedBox(height: 4), fit(notes![key]!, text.bodySmall)],
        ],
      );
    }

    final row = Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final (i, (key, label, color)) in macros.indexed) ...[
          if (i > 0) SizedBox(width: single ? 14 : 10),
          Expanded(
            child: single
                ? column(key, label, color)
                : Card(
                    // Juga dipakai di lembar bawah yang warnanya sama dengan kartu.
                    color: Theme.of(context).colorScheme.surfaceContainer,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
                      child: column(key, label, color),
                    ),
                  ),
          ),
        ],
      ],
    );
    return single ? Card(child: Padding(padding: const EdgeInsets.all(16), child: row)) : row;
  }
}

/// Bar progres bulat untuk makro/air.
class SoftProgressBar extends StatelessWidget {
  final double value;
  final Color color;
  final double height;

  const SoftProgressBar({
    super.key,
    required this.value,
    required this.color,
    this.height = 8,
  });

  @override
  Widget build(BuildContext context) {
    final clamped = value.isNaN ? 0.0 : value.clamp(0.0, 1.0);
    return ClipRRect(
      borderRadius: BorderRadius.circular(height),
      child: TweenAnimationBuilder<double>(
        tween: Tween(begin: 0, end: clamped),
        duration: MediaQuery.disableAnimationsOf(context)
            ? Duration.zero
            : const Duration(milliseconds: 700),
        curve: Curves.easeOutCubic,
        builder: (context, animated, _) => LinearProgressIndicator(
          value: animated,
          minHeight: height,
          color: color,
          backgroundColor: color.withValues(alpha: 0.22),
        ),
      ),
    );
  }
}

/// Tampilan kosong yang ramah.
class EmptyState extends StatelessWidget {
  final IconData icon;
  final String title;
  final String? message;
  final Widget? action;

  const EmptyState({
    super.key,
    required this.icon,
    required this.title,
    this.message,
    this.action,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 28, horizontal: 24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          IconBadge(icon: icon, color: scheme.primary, size: 56),
          const SizedBox(height: 14),
          Text(
            title,
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.titleSmall,
          ),
          if (message != null) ...[
            const SizedBox(height: 6),
            Text(
              message!,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ],
          if (action != null) ...[
            const SizedBox(height: 14),
            action!,
          ],
        ],
      ),
    );
  }
}

/// Angka desimal dengan koma (gaya Indonesia), mis. 62,0.
String formatDecimal(num value, int digits) => value.toStringAsFixed(digits).replaceAll('.', ',');

/// Format angka dengan pemisah ribuan ala Indonesia (1.250).
String formatThousands(num value) {
  final rounded = value.round();
  final negative = rounded < 0;
  final digits = rounded.abs().toString();
  final buffer = StringBuffer();
  for (var i = 0; i < digits.length; i++) {
    if (i > 0 && (digits.length - i) % 3 == 0) buffer.write('.');
    buffer.write(digits[i]);
  }
  return negative ? '-$buffer' : buffer.toString();
}

/// Salam sesuai waktu lokal.
String greetingFor(DateTime time) {
  final hour = time.hour;
  if (hour < 11) return 'Selamat pagi';
  if (hour < 15) return 'Selamat siang';
  if (hour < 19) return 'Selamat sore';
  return 'Selamat malam';
}

/// Tanggal panjang bahasa Indonesia, misalnya "Rabu, 19 November".
String formatLongDate(DateTime date, {bool withYear = false}) {
  const days = ['Senin', 'Selasa', 'Rabu', 'Kamis', 'Jumat', 'Sabtu', 'Minggu'];
  const months = [
    'Januari', 'Februari', 'Maret', 'April', 'Mei', 'Juni', 'Juli',
    'Agustus', 'September', 'Oktober', 'November', 'Desember',
  ];
  final base = '${days[date.weekday - 1]}, ${date.day} ${months[date.month - 1]}';
  return withYear ? '$base ${date.year}' : base;
}
