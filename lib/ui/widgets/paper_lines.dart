import 'package:flutter/material.dart';

import '../theme/tokens.dart';

/// Grey ruled lines inside [margin], the mockups' stand-in for page content.
class PaperLines extends StatelessWidget {
  const PaperLines({
    super.key,
    this.margin = const EdgeInsets.symmetric(
      vertical: AppSpace.s24,
      horizontal: AppSpace.s16,
    ),
  });

  final EdgeInsets margin;

  @override
  Widget build(BuildContext context) =>
      CustomPaint(painter: _LinesPainter(margin), size: Size.infinite);
}

class _LinesPainter extends CustomPainter {
  const _LinesPainter(this.margin);

  final EdgeInsets margin;

  static final _line = Paint()..color = AppColors.ink.withValues(alpha: 0.16);

  @override
  void paint(Canvas canvas, Size size) {
    final area = margin.deflateRect(Offset.zero & size);
    for (var y = area.top; y + 2 <= area.bottom; y += AppSpace.s12) {
      canvas.drawRect(Rect.fromLTWH(area.left, y, area.width, 2), _line);
    }
  }

  @override
  bool shouldRepaint(_LinesPainter oldDelegate) => oldDelegate.margin != margin;
}
