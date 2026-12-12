import 'package:flutter/material.dart';
import '../theme/app_theme.dart';

/// Pixel-style "SWE_" wordmark reflecting the SUST SWE Society brand palette:
/// Deep charcoal (#231F20) lettering and underscore with crimson (#E5191D) pixel highlights.
class SweWordmark extends StatelessWidget {
  final double height;
  const SweWordmark({super.key, this.height = 24});

  @override
  Widget build(BuildContext context) {
    final fontSize = height * 0.92;
    final pixelSize = (height * 0.16).clamp(3.0, 8.0);

    return Semantics(
      label: 'SUST SWE Society',
      child: Row(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Stack(
            clipBehavior: Clip.none,
            children: [
              Text(
                'SWE',
                style: TextStyle(
                  fontFamily: 'monospace',
                  fontSize: fontSize,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 1.5,
                  height: 1.0,
                  color: AppColors.ink,
                ),
              ),
              Positioned(
                top: -pixelSize * 0.4,
                right: -pixelSize * 0.5,
                child: Container(
                  width: pixelSize,
                  height: pixelSize,
                  color: AppColors.primary,
                ),
              ),
              Positioned(
                top: pixelSize * 0.9,
                right: -pixelSize * 1.4,
                child: Container(
                  width: pixelSize * 0.8,
                  height: pixelSize * 0.8,
                  color: AppColors.primary,
                ),
              ),
            ],
          ),
          SizedBox(width: pixelSize * 0.6),
          Container(
            width: fontSize * 0.55,
            height: (height * 0.14).clamp(2.5, 6.0),
            margin: EdgeInsets.only(bottom: height * 0.06),
            color: AppColors.ink,
          ),
        ],
      ),
    );
  }
}
