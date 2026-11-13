import 'dart:math' as math;

import '../core/model/norm_point.dart';
import '../core/model/page_outline.dart';
import '../imaging/homography.dart';

const _samplesPerSpan = 32;

/// Throws [ArgumentError] unless [outline] bounds a page that can be flattened.
void checkOutline(PageOutline outline) {
  if (!outline.isValid) {
    throw ArgumentError.value(
      outline,
      'outline',
      'is not a valid page outline',
    );
  }
  for (final (a, b) in [(Side.top, Side.bottom), (Side.right, Side.left)]) {
    if (_polylinesCross(outline.sideCurve(a), outline.sideCurve(b))) {
      throw ArgumentError.value(
        outline,
        'outline',
        'its ${a.name} side crosses its ${b.name} side',
      );
    }
  }
}

/// Maps the output page's (u, v) in [0, 1]² to source pixels, sending each rectangle edge onto its side curve.
///
/// A Coons patch built in the corner homography's rectified frame, so perspective stays exact
/// and a straight outline reduces to the plain homography.
final class PageMapping {
  factory PageMapping(PageOutline outline, int imageWidth, int imageHeight) {
    Point2 px(NormPoint p) => (p.x * imageWidth, p.y * imageHeight);
    final corners = [for (final p in outline.corners.asList) px(p)];
    final toSource = Homography.between(_unitSquare, corners);
    final toRectified = Homography.between(corners, _unitSquare);
    _ArcCurve side(Side s, {bool reversed = false}) {
      final points = [
        for (final p in outline.sideCurve(s, samplesPerSpan: _samplesPerSpan))
          toRectified.apply(px(p).$1, px(p).$2),
      ];
      return _ArcCurve(reversed ? points.reversed.toList() : points);
    }

    return PageMapping._(
      toSource,
      side(Side.top),
      side(Side.right),
      side(Side.bottom, reversed: true),
      side(Side.left, reversed: true),
    );
  }

  PageMapping._(
    this._toSource,
    this._top,
    this._right,
    this._bottom,
    this._left,
  );

  final Homography _toSource;
  final _ArcCurve _top;
  final _ArcCurve _right;
  final _ArcCurve _bottom;
  final _ArcCurve _left;

  Point2 apply(double u, double v) {
    final (tx, ty) = _top.at(u);
    final (bx, by) = _bottom.at(u);
    final (lx, ly) = _left.at(v);
    final (rx, ry) = _right.at(v);
    // The bilinear blend of the rectified corners (0,0), (1,0), (1,1), (0,1) is (u, v) itself.
    final x = (1 - v) * tx + v * bx + (1 - u) * lx + u * rx - u;
    final y = (1 - v) * ty + v * by + (1 - u) * ly + u * ry - v;
    return _toSource.apply(x, y);
  }
}

const _unitSquare = [(0.0, 0.0), (1.0, 0.0), (1.0, 1.0), (0.0, 1.0)];

/// A polyline parameterised by arc length over [0, 1].
final class _ArcCurve {
  _ArcCurve(this._points) : _at = List.filled(_points.length, 0) {
    for (var i = 1; i < _points.length; i++) {
      final (ax, ay) = _points[i - 1];
      final (bx, by) = _points[i];
      _at[i] =
          _at[i - 1] + math.sqrt((bx - ax) * (bx - ax) + (by - ay) * (by - ay));
    }
  }

  final List<Point2> _points;
  final List<double> _at;

  Point2 at(double t) {
    final s = t.clamp(0.0, 1.0) * _at.last;
    var lo = 0;
    var hi = _at.length - 1;
    while (hi - lo > 1) {
      final mid = (lo + hi) >> 1;
      if (_at[mid] <= s) {
        lo = mid;
      } else {
        hi = mid;
      }
    }
    final span = _at[hi] - _at[lo];
    final f = span == 0 ? 0.0 : (s - _at[lo]) / span;
    final (ax, ay) = _points[lo];
    final (bx, by) = _points[hi];
    return (ax + (bx - ax) * f, ay + (by - ay) * f);
  }
}

bool _polylinesCross(List<NormPoint> a, List<NormPoint> b) {
  for (var i = 0; i + 1 < a.length; i++) {
    for (var j = 0; j + 1 < b.length; j++) {
      if (_segmentsCross(a[i], a[i + 1], b[j], b[j + 1])) return true;
    }
  }
  return false;
}

bool _segmentsCross(NormPoint p, NormPoint q, NormPoint r, NormPoint s) {
  double side(NormPoint a, NormPoint b, NormPoint c) =>
      (b.x - a.x) * (c.y - a.y) - (b.y - a.y) * (c.x - a.x);
  return side(p, q, r) * side(p, q, s) <= 0 &&
      side(r, s, p) * side(r, s, q) <= 0;
}
