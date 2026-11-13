import 'dart:math' as math;

import '../core/model/corners.dart';
import '../core/model/norm_point.dart';
import '../core/model/page_outline.dart';
import '../core/model/page_size.dart';
import '../core/model/page_size_choice.dart';

const _maxDpi = 300.0;
const _mmPerInch = 25.4;

/// A Pixel 7 main camera is 24 mm equivalent: its focal length is 24 / 43.27 of the image diagonal.
const _typicalFocalPerDiagonal = 0.555;

/// The flattened size of [outline] in an [imageWidth] x [imageHeight] photo.
///
/// Each axis gets at most the photo's detail there (the mean length of the two sides along it),
/// and a fixed size at most 300 dpi.
PixelSize outputSize(
  PageOutline outline,
  PageSizeChoice choice,
  int imageWidth,
  int imageHeight,
) {
  double arc(Side s) => _length(
    outline.sideCurve(s, samplesPerSpan: 32),
    imageWidth,
    imageHeight,
  );
  final across = (arc(Side.top) + arc(Side.bottom)) / 2;
  final down = (arc(Side.right) + arc(Side.left)) / 2;
  switch (choice) {
    case FixedPageSize(:final size):
      final widthIn = size.widthMm / _mmPerInch;
      final heightIn = size.heightMm / _mmPerInch;
      final dpi = [_maxDpi, across / widthIn, down / heightIn].reduce(math.min);
      return _pixels(widthIn * dpi, heightIn * dpi);
    case AutoPageSize():
      final c = outline.corners;
      final aspect =
          across /
          down *
          _trueAspect(c, imageWidth, imageHeight) /
          _chordAspect(c, imageWidth, imageHeight);
      final width = math.min(across, down * aspect);
      return _pixels(width, width / aspect);
  }
}

PixelSize _pixels(double w, double h) =>
    PixelSize(math.max(1, w.round()), math.max(1, h.round()));

double _length(List<NormPoint> curve, int w, int h) {
  var sum = 0.0;
  for (var i = 1; i < curve.length; i++) {
    final dx = (curve[i].x - curve[i - 1].x) * w;
    final dy = (curve[i].y - curve[i - 1].y) * h;
    sum += math.sqrt(dx * dx + dy * dy);
  }
  return sum;
}

double _chordAspect(Corners c, int w, int h) {
  double len(NormPoint a, NormPoint b) => _length([a, b], w, h);
  return (len(c.topLeft, c.topRight) + len(c.bottomLeft, c.bottomRight)) /
      (len(c.topLeft, c.bottomLeft) + len(c.topRight, c.bottomRight));
}

typedef _V3 = (double, double, double);

/// Width over height of the rectangle whose photo is [c] (Zhang and He, "Whiteboard scanning", 2007).
///
/// The focal length comes from the quad when both vanishing points are finite and give a
/// plausible lens, else from [_typicalFocalPerDiagonal]; the principal point is the image centre.
double _trueAspect(Corners c, int w, int h) {
  _V3 m(NormPoint p) => (p.x * w - w / 2, p.y * h - h / 2, 1);
  final m1 = m(c.topLeft);
  final m2 = m(c.topRight);
  final m3 = m(c.bottomLeft);
  final m4 = m(c.bottomRight);
  final k2 = _dot(_cross(m1, m4), m3) / _dot(_cross(m2, m4), m3);
  final k3 = _dot(_cross(m1, m4), m2) / _dot(_cross(m3, m4), m2);
  final n2 = _minus(_scale(m2, k2), m1);
  final n3 = _minus(_scale(m3, k3), m1);
  final diagonal = math.sqrt(w * w + h * h.toDouble());
  final estimated = -(n2.$1 * n3.$1 + n2.$2 * n3.$2) / (n2.$3 * n3.$3);
  final plausible =
      estimated.isFinite &&
      estimated > math.pow(0.2 * diagonal, 2) &&
      estimated < math.pow(5 * diagonal, 2);
  final f2 = plausible
      ? estimated
      : math.pow(_typicalFocalPerDiagonal * diagonal, 2);
  double norm(_V3 n) => (n.$1 * n.$1 + n.$2 * n.$2) / f2 + n.$3 * n.$3;
  return math.sqrt(norm(n2) / norm(n3));
}

_V3 _cross(_V3 a, _V3 b) => (
  a.$2 * b.$3 - a.$3 * b.$2,
  a.$3 * b.$1 - a.$1 * b.$3,
  a.$1 * b.$2 - a.$2 * b.$1,
);

double _dot(_V3 a, _V3 b) => a.$1 * b.$1 + a.$2 * b.$2 + a.$3 * b.$3;

_V3 _scale(_V3 a, double k) => (a.$1 * k, a.$2 * k, a.$3 * k);

_V3 _minus(_V3 a, _V3 b) => (a.$1 - b.$1, a.$2 - b.$2, a.$3 - b.$3);
