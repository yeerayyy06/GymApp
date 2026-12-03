import 'dart:math' as math;

import 'package:flutter/material.dart';

/// Marca de la app: mancuerna blanca inclinada sobre fondo grafito, la
/// misma geometría que el icono de inicio (web/icons).
class AppMark extends StatelessWidget {
  const AppMark({super.key, this.size = 88});

  final double size;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(size * 0.225),
        boxShadow: const [
          BoxShadow(color: Color(0x99000000), blurRadius: 30, offset: Offset(0, 12)),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(size * 0.225),
        child: CustomPaint(size: Size.square(size), painter: _MarkPainter()),
      ),
    );
  }
}

class _MarkPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    canvas.drawRect(
      rect,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFF2C2C30), Color(0xFF050505)],
        ).createShader(rect),
    );
    final s = size.width / 512;
    canvas.save();
    canvas.translate(size.width / 2, size.height / 2);
    canvas.rotate(-math.pi / 4);
    canvas.scale(s);
    final metal = Paint()
      ..shader = const LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [Color(0xFFFFFFFF), Color(0xFFC9C9CF)],
      ).createShader(const Rect.fromLTWH(-182, -104, 364, 208));
    void bar(double x, double y, double w, double h, double r) => canvas.drawRRect(
          RRect.fromRectAndRadius(Rect.fromLTWH(x, y, w, h), Radius.circular(r)),
          metal,
        );
    bar(-72, -17, 144, 34, 12);
    bar(66, -104, 48, 208, 20);
    bar(-114, -104, 48, 208, 20);
    bar(122, -74, 36, 148, 16);
    bar(-158, -74, 36, 148, 16);
    bar(156, -20, 26, 40, 10);
    bar(-182, -20, 26, 40, 10);
    canvas.restore();
  }

  @override
  bool shouldRepaint(_MarkPainter oldDelegate) => false;
}
