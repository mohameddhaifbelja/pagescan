import 'corners.dart';
import 'norm_point.dart';

/// A page side; side i runs clockwise from corner i to corner i + 1 (top: TL to TR, bottom: BR to BL).
enum Side { top, right, bottom, left }

/// A page's four corners plus up to [maxSidePoints] control points per side that bend that side.
class PageOutline {
  PageOutline(
    this.corners, {
    List<NormPoint> top = const [],
    List<NormPoint> right = const [],
    List<NormPoint> bottom = const [],
    List<NormPoint> left = const [],
  }) : _sides = List.unmodifiable([
         for (final side in [top, right, bottom, left])
           List<NormPoint>.unmodifiable(side),
       ]) {
    for (final side in Side.values) {
      if (pointsOn(side).length > maxSidePoints) {
        throw ArgumentError.value(side, 'side', 'holds over $maxSidePoints');
      }
    }
  }

  factory PageOutline.fromJson(Map<String, Object?> json) {
    List<NormPoint> points(String key) => [
      for (final p in json[key] as List<Object?>) NormPoint.fromJson(p),
    ];
    final [tl, tr, br, bl] = points('corners');
    return PageOutline(
      Corners(topLeft: tl, topRight: tr, bottomRight: br, bottomLeft: bl),
      top: points('top'),
      right: points('right'),
      bottom: points('bottom'),
      left: points('left'),
    );
  }

  static const maxSidePoints = 3;

  final Corners corners;
  final List<List<NormPoint>> _sides;

  /// The side's control points, ordered clockwise from its start corner.
  List<NormPoint> pointsOn(Side side) => _sides[side.index];

  bool get isStraight => _sides.every((s) => s.isEmpty);

  /// True when the corners are convex, every point lies within the image, and each side's points run in order between its corners without reaching the opposite side.
  bool get isValid =>
      corners.isConvex &&
      [
        ...corners.asList,
        ..._sides.expand((s) => s),
      ].every((p) => p.isInsideImage) &&
      Side.values.every(_isOrdered);

  /// The side as a curve from its start corner, through its points, to its end corner, clamped to the image.
  List<NormPoint> sideCurve(Side side, {int samplesPerSpan = 8}) {
    final (start, end) = _ends(side);
    return [
      for (final p in sampleCatmullRom([
        start,
        ...pointsOn(side),
        end,
      ], samplesPerSpan: samplesPerSpan))
        NormPoint(p.x.clamp(0.0, 1.0), p.y.clamp(0.0, 1.0)),
    ];
  }

  PageOutline moveCorner(int index, NormPoint p) =>
      _with(corners: corners.copyWithCorner(index, p));

  /// Inserts [p] where its projection on the side's chord puts it; throws [StateError] on a full side.
  PageOutline addSidePoint(Side side, NormPoint p) {
    final points = pointsOn(side);
    if (points.length == maxSidePoints) {
      throw StateError('$side already holds $maxSidePoints points');
    }
    final along = _alongChord(side);
    final at = points.indexWhere((q) => along(q) > along(p));
    return _withSide(
      side,
      [...points]..insert(at == -1 ? points.length : at, p),
    );
  }

  /// Moves the point at [index] without reordering, so a drag keeps its index.
  PageOutline moveSidePoint(Side side, int index, NormPoint p) =>
      _withSide(side, [...pointsOn(side)]..[index] = p);

  PageOutline removeSidePoint(Side side, int index) =>
      _withSide(side, [...pointsOn(side)]..removeAt(index));

  Map<String, Object?> toJson() => {
    'corners': [for (final p in corners.asList) p.toJson()],
    for (final side in Side.values)
      side.name: [for (final p in pointsOn(side)) p.toJson()],
  };

  (NormPoint, NormPoint) _ends(Side side) {
    final c = corners.asList;
    return (c[side.index], c[(side.index + 1) % 4]);
  }

  double Function(NormPoint) _alongChord(Side side) {
    final (a, b) = _ends(side);
    final dx = b.x - a.x;
    final dy = b.y - a.y;
    return (p) => (p.x - a.x) * dx + (p.y - a.y) * dy;
  }

  bool _isOrdered(Side side) {
    final along = _alongChord(side);
    final opposite = Side.values[(side.index + 2) % 4];
    var last = 0.0;
    for (final p in pointsOn(side)) {
      final t = along(p);
      if (t <= last || _inwardOf(opposite, p) <= 0) return false;
      last = t;
    }
    return last < along(_ends(side).$2);
  }

  /// Positive when [p] lies on the page's side of [side]'s chord.
  double _inwardOf(Side side, NormPoint p) {
    final (a, b) = _ends(side);
    return (b.x - a.x) * (p.y - a.y) - (b.y - a.y) * (p.x - a.x);
  }

  PageOutline _withSide(Side side, List<NormPoint> points) =>
      _with(sides: [..._sides]..[side.index] = points);

  PageOutline _with({Corners? corners, List<List<NormPoint>>? sides}) {
    final [top, right, bottom, left] = sides ?? _sides;
    return PageOutline(
      corners ?? this.corners,
      top: top,
      right: right,
      bottom: bottom,
      left: left,
    );
  }

  @override
  bool operator ==(Object other) =>
      other is PageOutline &&
      other.corners == corners &&
      Side.values.every((s) => _samePoints(other.pointsOn(s), pointsOn(s)));

  @override
  int get hashCode =>
      Object.hash(corners, Object.hashAll(_sides.expand((s) => s)));

  @override
  String toString() => 'PageOutline($corners, $_sides)';
}

bool _samePoints(List<NormPoint> a, List<NormPoint> b) =>
    a.length == b.length &&
    Iterable<int>.generate(a.length).every((i) => a[i] == b[i]);

/// Samples a uniform Catmull-Rom spline through [points], [samplesPerSpan] steps per span, ends included.
///
/// The end tangents come from phantom points mirrored through the ends, so two points give a straight line.
List<NormPoint> sampleCatmullRom(
  List<NormPoint> points, {
  int samplesPerSpan = 8,
}) {
  if (points.length < 2) {
    throw ArgumentError.value(points, 'points', 'needs at least 2');
  }
  if (samplesPerSpan < 1) {
    throw ArgumentError.value(samplesPerSpan, 'samplesPerSpan', 'must be >= 1');
  }
  NormPoint mirror(NormPoint end, NormPoint next) =>
      NormPoint(2 * end.x - next.x, 2 * end.y - next.y);
  final p = [
    mirror(points.first, points[1]),
    ...points,
    mirror(points.last, points[points.length - 2]),
  ];
  return [
    for (var span = 0; span < points.length - 1; span++)
      for (var i = 0; i < samplesPerSpan; i++)
        _catmullRom(
          p[span],
          p[span + 1],
          p[span + 2],
          p[span + 3],
          i / samplesPerSpan,
        ),
    points.last,
  ];
}

NormPoint _catmullRom(
  NormPoint p0,
  NormPoint p1,
  NormPoint p2,
  NormPoint p3,
  double t,
) {
  double axis(double a, double b, double c, double d) =>
      0.5 *
      (2 * b +
          (c - a) * t +
          (2 * a - 5 * b + 4 * c - d) * t * t +
          (3 * b - a - 3 * c + d) * t * t * t);
  return NormPoint(axis(p0.x, p1.x, p2.x, p3.x), axis(p0.y, p1.y, p2.y, p3.y));
}
