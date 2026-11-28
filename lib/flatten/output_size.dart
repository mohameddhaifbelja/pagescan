import 'dart:math' as math;

import '../core/model/corners.dart';
import '../core/model/norm_point.dart';
import '../core/model/page_outline.dart';
import '../core/model/page_size.dart';
import '../core/model/page_size_choice.dart';

const _maxDpi = 300.0;
const _mmPerInch = 25.4;

/// The diagonal of a 35 mm film frame, in mm.
const _filmDiagonalMm = 43.27;

/// A typical phone main camera is 24 mm equivalent, used when the photo names no plausible focal.
// Estimating the focal from 4 noisy corners was off by up to 80%, so it is never guessed from them.
const _typicalFocal35mm = 24;

/// 35 mm equivalent focals outside this range are taken as bad EXIF.
const _minFocal35mm = 8;
const _maxFocal35mm = 600;

/// The flattened size of [outline] in an [imageWidth] x [imageHeight] photo.
///
/// Each axis gets at most the photo's detail there (the mean length of the two sides along it),
/// and a fixed size at most 300 dpi. Auto corrects perspective with the photo's 35 mm equivalent
/// [focal35mm] from its EXIF, or a typical phone lens without one.
PixelSize outputSize(
  PageOutline outline,
  PageSizeChoice choice,
  int imageWidth,
  int imageHeight, {
  int? focal35mm,
}) {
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
          _trueAspect(
            c,
            imageWidth,
            imageHeight,
            _focalPerDiagonal(focal35mm),
          ) /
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

double _focalPerDiagonal(int? focal35mm) {
  final focal =
      focal35mm != null &&
          focal35mm >= _minFocal35mm &&
          focal35mm <= _maxFocal35mm
      ? focal35mm
      : _typicalFocal35mm;
  return focal / _filmDiagonalMm;
}

typedef _V3 = (double, double, double);

/// Width over height of the rectangle whose photo is [c] (Zhang and He, "Whiteboard scanning", 2007).
///
/// Assumes a lens of [focalPerDiagonal] times the image diagonal, centred on the image.
double _trueAspect(Corners c, int w, int h, double focalPerDiagonal) {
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
  final f2 = math.pow(focalPerDiagonal * diagonal, 2);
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
