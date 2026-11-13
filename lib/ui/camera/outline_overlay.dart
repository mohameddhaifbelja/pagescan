import 'package:flutter/material.dart';

import '../../core/model/norm_point.dart';
import '../../core/model/page_outline.dart';
import '../theme/tokens.dart';
import 'frame_geometry.dart';

/// Draws a frame-space [outline] over a preview of upright size [shown] that covers this box.
class PageOutlineOverlay extends StatelessWidget {
  const PageOutlineOverlay({
    super.key,
    required this.outline,
    required this.quarterTurns,
    required this.shown,
  });

  final PageOutline outline;
  final int quarterTurns;
  final Size shown;

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      size: Size.infinite,
      painter: _OutlinePainter(outline, quarterTurns, shown),
    );
  }
}

class _OutlinePainter extends CustomPainter {
  _OutlinePainter(this.outline, this.quarterTurns, this.shown);

  final PageOutline outline;
  final int quarterTurns;
  final Size shown;

  static const _dotRadius = 10.0;
  static const _ring = 4.0;

  @override
  void paint(Canvas canvas, Size size) {
    Offset toView(NormPoint p) =>
        frameToView(p, quarterTurns: quarterTurns, shown: shown, view: size);
    final points = [
      for (final side in Side.values) ...outline.sideCurve(side).map(toView),
    ];
    final path = Path()..addPolygon(points, true);
    final stroke = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = _ring
      ..strokeJoin = StrokeJoin.round;
    canvas
      ..drawPath(
        path,
        Paint.from(stroke)
          ..color = AppColors.outline.withValues(alpha: 0.48)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, AppSpace.s16),
      )
      ..drawPath(
        path,
        Paint()..color = AppColors.outline.withValues(alpha: 0.16),
      )
      ..drawPath(path, stroke..color = AppColors.outline);
    for (final corner in outline.corners.asList.map(toView)) {
      canvas
        ..drawCircle(
          corner,
          _dotRadius + _ring,
          Paint()..color = AppColors.outline,
        )
        ..drawCircle(corner, _dotRadius, Paint()..color = AppColors.onDark);
    }
  }

  @override
  bool shouldRepaint(_OutlinePainter old) =>
      old.outline != outline ||
      old.quarterTurns != quarterTurns ||
      old.shown != shown;
}
