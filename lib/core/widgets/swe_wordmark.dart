import 'package:flutter/material.dart';
import '../theme/app_theme.dart';

/// Official full SUST SWE Society logo ("SWE_ / ociety") from uploaded brand asset.
class SweLogo extends StatelessWidget {
  final double height;
  const SweLogo({super.key, this.height = 72});

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'SUST SWE Society',
      child: Image.asset(
        'assets/images/swe_society_logo.png',
        height: height,
        fit: BoxFit.contain,
        errorBuilder: (_, _, _) => SweWordmark(height: height * 0.45),
      ),
    );
  }
}

/// Crisp 22x7 pixel-block "SWE_" wordmark matching the Stitch design system:
/// Charcoal (#231F20) pixel blocks with selective crimson (#E5191D) pixel highlights.
class SweWordmark extends StatelessWidget {
  final double height;
  const SweWordmark({super.key, this.height = 21});

  @override
  Widget build(BuildContext context) {
    final width = height * (22 / 7);
    return Semantics(
      label: 'SUST SWE Society',
      child: SizedBox(
        width: width,
        height: height,
        child: CustomPaint(
          painter: _SwePixelPainter(),
        ),
      ),
    );
  }
}

class _SwePixelPainter extends CustomPainter {
  static const _inkRects = <(double, double, double, double)>[
    // S
    (1, 0, 3, 1),
    (0, 1, 1, 1),
    (0, 2, 1, 1),
    (1, 3, 3, 1),
    (4, 4, 1, 1),
    (4, 5, 1, 1),
    (0, 6, 4, 1),
    // W
    (6, 0, 1, 5),
    (10, 0, 1, 5),
    (8, 4, 1, 1),
    (7, 5, 1, 1),
    (9, 5, 1, 1),
    (7, 6, 1, 1),
    (9, 6, 1, 1),
    // E
    (12, 0, 1, 7),
    (13, 0, 4, 1),
    (13, 3, 2, 1),
    (13, 6, 4, 1),
    // _
    (18, 6, 3, 1),
  ];

  static const _crimsonRects = <(double, double, double, double)>[
    (4, 0, 1, 1), // S top-right accent
    (8, 3, 1, 1), // W center accent
    (15, 3, 1, 1), // E middle-bar accent
    (21, 6, 1, 1), // underscore tip accent
  ];

  @override
  void paint(Canvas canvas, Size size) {
    final ux = size.width / 22;
    final uy = size.height / 7;
    final inkPaint = Paint()..color = AppColors.ink;
    final crimsonPaint = Paint()..color = AppColors.primary;

    for (final (x, y, w, h) in _inkRects) {
      canvas.drawRect(Rect.fromLTWH(x * ux, y * uy, w * ux, h * uy), inkPaint);
    }
    for (final (x, y, w, h) in _crimsonRects) {
      canvas.drawRect(
        Rect.fromLTWH(x * ux, y * uy, w * ux, h * uy),
        crimsonPaint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
