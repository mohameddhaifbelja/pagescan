import 'package:flutter/material.dart';

import '../theme/tokens.dart';

/// A blank page drawn as ruled lines, the mockups' stand-in for page content.
class PaperLines extends StatelessWidget {
  const PaperLines({super.key});

  @override
  Widget build(BuildContext context) {
    return const Padding(
      padding: EdgeInsets.symmetric(
        vertical: AppSpace.s24,
        horizontal: AppSpace.s16,
      ),
      child: CustomPaint(painter: _LinesPainter(), size: Size.infinite),
    );
  }
}

class _LinesPainter extends CustomPainter {
  const _LinesPainter();

  static final _line = Paint()..color = AppColors.ink.withValues(alpha: 0.16);

  @override
  void paint(Canvas canvas, Size size) {
    for (var y = 0.0; y + 2 <= size.height; y += AppSpace.s12) {
      canvas.drawRect(Rect.fromLTWH(0, y, size.width, 2), _line);
    }
  }

  @override
  bool shouldRepaint(_LinesPainter oldDelegate) => false;
}
