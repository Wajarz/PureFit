import 'dart:math' as math;

import 'package:flutter/material.dart';

/// Ilustrasi piring makan Indonesia dari atas: nasi, telur ceplok, ayam, sambal,
/// timun, dan selada. Digambar dengan kode (tanpa foto), hanya hiasan.
class PlateArt extends StatelessWidget {
  final double size;

  const PlateArt({super.key, required this.size});

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
        child: CustomPaint(size: Size.square(size), painter: const _PlatePainter()),
      );
}

class _PlatePainter extends CustomPainter {
  const _PlatePainter();

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / 200);
    final p = Paint()..isAntiAlias = true;
    void circle(double x, double y, double r, Color c) => canvas.drawCircle(Offset(x, y), r, p..color = c);

    // piring
    circle(100, 100, 98, const Color(0xFFE3E7DE));
    circle(100, 100, 95, const Color(0xFFFFFFFF));
    circle(100, 100, 76, const Color(0xFFEDF0E9));
    circle(100, 100, 74, const Color(0xFFF9FAF7));

    // selada di belakang
    void leaf(double x, double y, double r, double turn, Color c) {
      final path = Path();
      for (var i = 0; i <= 72; i++) {
        final t = i / 72 * 2 * math.pi;
        final wave = r * (1 + 0.09 * math.sin(t * 9));
        final o = Offset(x + wave * math.cos(t + turn), y + wave * 0.8 * math.sin(t + turn));
        i == 0 ? path.moveTo(o.dx, o.dy) : path.lineTo(o.dx, o.dy);
      }
      canvas.drawPath(path..close(), p..color = c);
    }

    leaf(134, 64, 36, 0.4, const Color(0xFF7DBB35));
    leaf(140, 72, 28, 1.1, const Color(0xFF9AD14B));
    leaf(62, 66, 24, 0.9, const Color(0xFF7DBB35));

    // nasi
    circle(76, 118, 37, const Color(0xFFE9E3CF));
    circle(75, 116, 36, const Color(0xFFFFFDF4));
    final grain = Paint()
      ..color = const Color(0xFFE4DCC2)
      ..strokeWidth = 2.2
      ..strokeCap = StrokeCap.round;
    final random = math.Random(7);
    for (var i = 0; i < 34; i++) {
      final a = random.nextDouble() * 2 * math.pi, d = math.sqrt(random.nextDouble()) * 30;
      final c = Offset(75 + d * math.cos(a), 116 + d * math.sin(a));
      final t = random.nextDouble() * math.pi;
      final v = Offset(math.cos(t), math.sin(t)) * 2.6;
      canvas.drawLine(c - v, c + v, grain);
    }

    // ayam goreng
    final chicken = Path()
      ..moveTo(110, 124)
      ..cubicTo(118, 104, 152, 104, 160, 122)
      ..cubicTo(168, 142, 146, 162, 126, 156)
      ..cubicTo(110, 152, 104, 140, 110, 124)
      ..close();
    canvas.drawPath(chicken.shift(const Offset(1.5, 2.5)), p..color = const Color(0xFF8A4A16));
    canvas.drawPath(chicken, p..color = const Color(0xFFC9782B));
    for (final (x, y, r) in [(124.0, 124.0, 5.0), (142.0, 120.0, 6.0), (150.0, 136.0, 5.0), (130.0, 142.0, 6.0), (118.0, 138.0, 3.5)]) {
      circle(x, y, r, const Color(0xFFE39B45));
    }

    // telur ceplok
    final egg = Path()
      ..moveTo(100, 50)
      ..cubicTo(116, 42, 136, 52, 134, 68)
      ..cubicTo(140, 82, 124, 98, 108, 92)
      ..cubicTo(90, 98, 78, 82, 84, 68)
      ..cubicTo(82, 56, 90, 50, 100, 50)
      ..close();
    canvas.drawPath(egg.shift(const Offset(1, 2)), p..color = const Color(0xFFDADFD3));
    canvas.drawPath(egg, p..color = const Color(0xFFFFFFFF));
    circle(109, 71, 14, const Color(0xFFF6B11E));
    circle(105, 67, 4.5, const Color(0xFFFCD56B));

    // timun
    for (final (x, y) in [(56.0, 76.0), (46.0, 92.0)]) {
      circle(x, y, 13, const Color(0xFF5E9E2E));
      circle(x, y, 11, const Color(0xFFDDF0B4));
      for (var k = 0; k < 6; k++) {
        final t = k * math.pi / 3;
        circle(x + 5 * math.cos(t), y + 5 * math.sin(t), 1.3, const Color(0xFFB4D67C));
      }
    }

    // sambal
    circle(106, 160, 15, const Color(0xFFDADFD3));
    circle(106, 159, 14, const Color(0xFFFFFFFF));
    circle(106, 159, 11, const Color(0xFFCB2F1F));
    for (final (x, y) in [(102.0, 156.0), (109.0, 155.0), (106.0, 163.0), (111.0, 161.0)]) {
      circle(x, y, 1.5, const Color(0xFFF2B04A));
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_PlatePainter oldDelegate) => false;
}
