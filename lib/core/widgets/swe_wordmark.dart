import 'package:flutter/material.dart';
import '../theme/app_theme.dart';

/// Exact 22x7 pixel-block "SWE_" wordmark from desgin.zip (crispEdges SVG replica).
class SweWordmark extends StatelessWidget {
  final double height;
  const SweWordmark({super.key, this.height = 21});

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'SUST SWE Society',
      child: CustomPaint(
        size: Size(height * (22 / 7), height),
        painter: const _SwePixelPainter(),
      ),
    );
  }
}

class _SwePixelPainter extends CustomPainter {
  const _SwePixelPainter();

  // (x, y, w, h, isCrimson) matching desgin.zip viewBox 0 0 22 7
  static const _rects = [
    // S
    (1, 0, 3, 1, false), (4, 0, 1, 1, true), (0, 1, 1, 2, false),
    (1, 3, 3, 1, false), (4, 4, 1, 2, false), (0, 6, 4, 1, false),
    // W
    (6, 0, 1, 5, false), (10, 0, 1, 5, false), (8, 3, 1, 1, true),
    (8, 4, 1, 1, false), (7, 5, 1, 2, false), (9, 5, 1, 2, false),
    // E
    (12, 0, 1, 7, false), (13, 0, 4, 1, false), (13, 3, 2, 1, false),
    (15, 3, 1, 1, true), (13, 6, 4, 1, false),
    // _
    (18, 6, 3, 1, false), (21, 6, 1, 1, true),
  ];

  @override
  void paint(Canvas canvas, Size size) {
    final unit = size.height / 7;
    final ink = Paint()..color = AppColors.ink;
    final red = Paint()..color = AppColors.primary;
    for (final (x, y, w, h, isRed) in _rects) {
      canvas.drawRect(
        Rect.fromLTWH(x * unit, y * unit, w * unit, h * unit),
        isRed ? red : ink,
      );
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
