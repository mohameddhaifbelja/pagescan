import 'dart:math' as math;
import 'package:flutter/painting.dart';

import '../core/model/norm_point.dart';

/// The rect an image of size [image] fills when contained and centred in [box].
Rect fitImageRect(Size image, Size box) {
  final scale = math.min(box.width / image.width, box.height / image.height);
  final fitted = image * scale;
  return Alignment.center.inscribe(fitted, Offset.zero & box);
}

Offset normToDisplay(NormPoint p, Rect imageRect) => Offset(
  imageRect.left + p.x * imageRect.width,
  imageRect.top + p.y * imageRect.height,
);

/// The normalized point under [o], clamped to the image.
NormPoint displayToNorm(Offset o, Rect imageRect) => NormPoint(
  ((o.dx - imageRect.left) / imageRect.width).clamp(0.0, 1.0),
  ((o.dy - imageRect.top) / imageRect.height).clamp(0.0, 1.0),
);

/// Index of the handle closest to [touch] within [radius], or null.
int? nearestHandle(List<Offset> handles, Offset touch, double radius) {
  int? best;
  var bestDistance = radius;
  for (var i = 0; i < handles.length; i++) {
    final distance = (handles[i] - touch).distance;
    if (distance <= bestDistance) {
      best = i;
      bestDistance = distance;
    }
  }
  return best;
}

/// Centre of a [size]-wide loupe in the top corner away from [finger].
Offset loupeCenter(Size area, Offset finger, double size) {
  const margin = 8.0;
  final half = size / 2;
  final x = finger.dx < area.width / 2
      ? area.width - margin - half
      : margin + half;
  return Offset(x, margin + half);
}
