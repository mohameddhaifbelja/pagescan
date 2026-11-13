import 'dart:math';
import 'dart:ui';

import '../../core/model/norm_point.dart';

/// Maps [p], normalised to a sensor frame needing [quarterTurns] clockwise to stand upright, into a [view] covered by the upright preview of size [shown].
Offset frameToView(
  NormPoint p, {
  required int quarterTurns,
  required Size shown,
  required Size view,
}) {
  final (x, y) = switch (quarterTurns % 4) {
    0 => (p.x, p.y),
    1 => (1 - p.y, p.x),
    2 => (1 - p.x, 1 - p.y),
    _ => (p.y, 1 - p.x),
  };
  final scale = max(view.width / shown.width, view.height / shown.height);
  final width = shown.width * scale;
  final height = shown.height * scale;
  return Offset(
    (view.width - width) / 2 + x * width,
    (view.height - height) / 2 + y * height,
  );
}
