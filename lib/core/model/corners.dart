import 'dart:math' as math;

import 'norm_point.dart';

/// The four corners of a page in an image, in clockwise order from the top-left.
class Corners {
  const Corners({
    required this.topLeft,
    required this.topRight,
    required this.bottomRight,
    required this.bottomLeft,
  });

  /// Orders four arbitrary points clockwise, starting at the one closest to the image's top-left.
  factory Corners.fromUnordered(List<NormPoint> points) {
    if (points.length != 4) {
      throw ArgumentError.value(points, 'points', 'must hold exactly 4 points');
    }
    final cx = points.map((p) => p.x).reduce((a, b) => a + b) / 4;
    final cy = points.map((p) => p.y).reduce((a, b) => a + b) / 4;
    double angle(NormPoint p) => math.atan2(p.y - cy, p.x - cx);
    // With y pointing down, ascending atan2 walks clockwise on screen.
    final clockwise = [...points]..sort((a, b) => angle(a).compareTo(angle(b)));
    final start = _indexOfTopLeft(clockwise);
    final ordered = [for (var i = 0; i < 4; i++) clockwise[(start + i) % 4]];
    return Corners._fromList(ordered);
  }

  /// A rectangle inset by [fraction] from every image edge.
  factory Corners.inset([double fraction = 0.1]) {
    if (!(fraction >= 0 && fraction < 0.5)) {
      throw ArgumentError.value(fraction, 'fraction', 'must be in [0, 0.5)');
    }
    final lo = fraction;
    final hi = 1 - fraction;
    return Corners(
      topLeft: NormPoint(lo, lo),
      topRight: NormPoint(hi, lo),
      bottomRight: NormPoint(hi, hi),
      bottomLeft: NormPoint(lo, hi),
    );
  }

  factory Corners._fromList(List<NormPoint> p) => Corners(
    topLeft: p[0],
    topRight: p[1],
    bottomRight: p[2],
    bottomLeft: p[3],
  );

  final NormPoint topLeft;
  final NormPoint topRight;
  final NormPoint bottomRight;
  final NormPoint bottomLeft;

  List<NormPoint> get asList => [topLeft, topRight, bottomRight, bottomLeft];

  /// True when the quad is strictly convex and wound clockwise, so it can be warped.
  bool get isConvex {
    final p = asList;
    for (var i = 0; i < 4; i++) {
      final a = p[i];
      final b = p[(i + 1) % 4];
      final c = p[(i + 2) % 4];
      final cross = (b.x - a.x) * (c.y - b.y) - (b.y - a.y) * (c.x - b.x);
      if (cross <= 0) return false;
    }
    return true;
  }

  /// Replaces the corner at [index] (0..3 as TL, TR, BR, BL).
  Corners copyWithCorner(int index, NormPoint p) {
    RangeError.checkValueInInterval(index, 0, 3, 'index');
    return Corners._fromList(asList..[index] = p);
  }

  static int _indexOfTopLeft(List<NormPoint> points) {
    var best = 0;
    for (var i = 1; i < points.length; i++) {
      final p = points[i];
      final b = points[best];
      final ps = p.x + p.y;
      final bs = b.x + b.y;
      if (ps < bs || (ps == bs && p.x < b.x)) best = i;
    }
    return best;
  }

  @override
  bool operator ==(Object other) =>
      other is Corners &&
      other.topLeft == topLeft &&
      other.topRight == topRight &&
      other.bottomRight == bottomRight &&
      other.bottomLeft == bottomLeft;

  @override
  int get hashCode => Object.hash(topLeft, topRight, bottomRight, bottomLeft);

  @override
  String toString() => 'Corners(${asList.join(', ')})';
}
