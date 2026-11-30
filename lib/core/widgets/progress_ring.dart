import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:purefit/core/theme/app_theme.dart';

/// Cincin progres dengan ujung membulat yang beranimasi halus setiap kali
/// nilainya berubah (tanpa animasi bila pengguna mematikan animasi).
class ProgressRing extends StatelessWidget {
  final double progress;
  final double size;
  final double strokeWidth;
  final Color? color;
  final Color? trackColor;
  final Widget? child;

  const ProgressRing({
    super.key,
    required this.progress,
    this.size = 140,
    this.strokeWidth = 12,
    this.color,
    this.trackColor,
    this.child,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final target = progress.isNaN ? 0.0 : progress.clamp(0.0, 1.0);
    final ringColor = color ?? scheme.primary;

    return SizedBox(
      width: size,
      height: size,
      child: TweenAnimationBuilder<double>(
        tween: Tween(begin: 0, end: target),
        duration: MediaQuery.disableAnimationsOf(context)
            ? Duration.zero
            : const Duration(milliseconds: 700),
        curve: Curves.easeOutCubic,
        builder: (context, value, child) {
          return CustomPaint(
            painter: _RingPainter(
              progress: value,
              strokeWidth: strokeWidth,
              color: ringColor,
              trackColor: trackColor ?? scheme.surfaceContainerHigh,
            ),
            child: child,
          );
        },
        child: Center(child: child),
      ),
    );
  }
}

/// Tiga cincin makro sepusat: protein (luar), karbo, lemak (dalam). Nilai 0..1.
class MacroRings extends StatelessWidget {
  final double protein;
  final double carbs;
  final double fat;
  final double size;

  const MacroRings({
    super.key,
    required this.protein,
    required this.carbs,
    required this.fat,
    this.size = 116,
  });

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final stroke = size * 0.09;
    final step = size * 0.24;
    return Stack(
      alignment: Alignment.center,
      children: [
        ProgressRing(progress: protein, size: size, strokeWidth: stroke, color: palette.protein),
        ProgressRing(progress: carbs, size: size - step, strokeWidth: stroke, color: palette.carbs),
        ProgressRing(progress: fat, size: size - step * 2, strokeWidth: stroke, color: palette.fat),
      ],
    );
  }
}

class _RingPainter extends CustomPainter {
  final double progress;
  final double strokeWidth;
  final Color color;
  final Color trackColor;

  _RingPainter({
    required this.progress,
    required this.strokeWidth,
    required this.color,
    required this.trackColor,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final arcRect = rect.deflate(strokeWidth / 2);

    final track = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..color = trackColor;
    canvas.drawArc(arcRect, 0, math.pi * 2, false, track);

    if (progress <= 0) return;

    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.round
      ..color = color;
    canvas.drawArc(
      arcRect,
      -math.pi / 2,
      math.pi * 2 * progress,
      false,
      paint,
    );
  }

  @override
  bool shouldRepaint(covariant _RingPainter oldDelegate) {
    return oldDelegate.progress != progress ||
        oldDelegate.color != color ||
        oldDelegate.trackColor != trackColor ||
        oldDelegate.strokeWidth != strokeWidth;
  }
}
