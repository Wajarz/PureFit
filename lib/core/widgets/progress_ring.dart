import 'dart:math' as math;

import 'package:flutter/material.dart';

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

/// Busur setengah lingkaran untuk satu angka utama (sisa kalori). [child] di tengah bawah.
class HalfGauge extends StatelessWidget {
  final double progress;
  final double width;
  final Color color;
  final Color trackColor;
  final Widget child;

  const HalfGauge({
    super.key,
    required this.progress,
    required this.color,
    required this.trackColor,
    required this.child,
    this.width = 220,
  });

  static const _stroke = 16.0;

  @override
  Widget build(BuildContext context) {
    final target = progress.isNaN ? 0.0 : progress.clamp(0.0, 1.0);
    return SizedBox(
      width: width,
      height: width / 2 + _stroke / 2,
      child: TweenAnimationBuilder<double>(
        tween: Tween(begin: 0, end: target),
        duration: MediaQuery.disableAnimationsOf(context)
            ? Duration.zero
            : const Duration(milliseconds: 700),
        curve: Curves.easeOutCubic,
        builder: (context, value, child) => CustomPaint(
          painter: _HalfGaugePainter(value, color, trackColor),
          child: child,
        ),
        child: Align(
          alignment: Alignment.bottomCenter,
          child: SizedBox(
            width: width - _stroke * 4,
            height: width / 2 - _stroke * 1.5,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.bottomCenter,
              child: child,
            ),
          ),
        ),
      ),
    );
  }
}

class _HalfGaugePainter extends CustomPainter {
  final double progress;
  final Color color;
  final Color trackColor;

  _HalfGaugePainter(this.progress, this.color, this.trackColor);

  @override
  void paint(Canvas canvas, Size size) {
    const stroke = HalfGauge._stroke;
    final rect = Rect.fromLTWH(stroke / 2, stroke / 2, size.width - stroke, size.width - stroke);
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.round;
    canvas.drawArc(rect, math.pi, math.pi, false, paint..color = trackColor);
    if (progress > 0) canvas.drawArc(rect, math.pi, math.pi * progress, false, paint..color = color);
  }

  @override
  bool shouldRepaint(_HalfGaugePainter old) =>
      old.progress != progress || old.color != color || old.trackColor != trackColor;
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
