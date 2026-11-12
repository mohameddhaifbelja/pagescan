import 'dart:math';

typedef Pt = Point<double>;

double _cross(Pt o, Pt a, Pt b) =>
    (a.x - o.x) * (b.y - o.y) - (a.y - o.y) * (b.x - o.x);

/// Convex hull without collinear points, wound clockwise on screen (y down).
List<Pt> convexHull(List<Pt> points) {
  final sorted = [...points]
    ..sort((a, b) => a.x != b.x ? a.x.compareTo(b.x) : a.y.compareTo(b.y));
  if (sorted.length < 3) return sorted;
  List<Pt> chain(Iterable<Pt> pts) {
    final out = <Pt>[];
    for (final p in pts) {
      while (out.length >= 2 && _cross(out[out.length - 2], out.last, p) <= 0) {
        out.removeLast();
      }
      out.add(p);
    }
    return out..removeLast();
  }

  return [...chain(sorted), ...chain(sorted.reversed)];
}

/// Shoelace area; positive for clockwise-on-screen winding.
double polygonArea(List<Pt> polygon) {
  var sum = 0.0;
  for (var i = 0; i < polygon.length; i++) {
    final a = polygon[i];
    final b = polygon[(i + 1) % polygon.length];
    sum += a.x * b.y - b.x * a.y;
  }
  return sum / 2;
}

/// Reduces a convex polygon to four vertices by repeatedly dropping the vertex that removes the least area.
List<Pt>? reduceToQuad(List<Pt> hull) {
  if (hull.length < 4) return null;
  final quad = [...hull];
  while (quad.length > 4) {
    var weakest = 0;
    var weakestArea = double.infinity;
    for (var i = 0; i < quad.length; i++) {
      final area = _cross(
        quad[(i - 1 + quad.length) % quad.length],
        quad[i],
        quad[(i + 1) % quad.length],
      ).abs();
      if (area < weakestArea) {
        weakestArea = area;
        weakest = i;
      }
    }
    quad.removeAt(weakest);
  }
  return quad;
}

/// Interior angle in degrees at each vertex of a polygon.
List<double> cornerAnglesDeg(List<Pt> polygon) => [
  for (var i = 0; i < polygon.length; i++)
    _angleDeg(
      polygon[(i - 1 + polygon.length) % polygon.length],
      polygon[i],
      polygon[(i + 1) % polygon.length],
    ),
];

double _angleDeg(Pt prev, Pt at, Pt next) {
  final a = prev - at;
  final b = next - at;
  final cos = (a.x * b.x + a.y * b.y) / (a.magnitude * b.magnitude);
  return acos(cos.clamp(-1.0, 1.0)) * 180 / pi;
}

/// Moves each corner of [quad] to where lines fitted to the [boundary] points along its two sides meet, undoing corner rounding.
///
/// Returns null when the boundary does not support a side, or two adjacent sides are parallel.
List<Pt>? refineQuad(List<Pt> quad, List<Pt> boundary) {
  final lines = <_Line>[];
  for (var i = 0; i < 4; i++) {
    final line = _fitSide(quad[i], quad[(i + 1) % 4], boundary);
    if (line == null) return null;
    lines.add(line);
  }
  final corners = <Pt>[];
  for (var i = 0; i < 4; i++) {
    final corner = _intersect(lines[(i + 3) % 4], lines[i]);
    if (corner == null) return null;
    corners.add(corner);
  }
  return corners;
}

/// Max distances, in pixels, of a boundary point from a rough side for it to count towards that side.
///
/// The wider band is a retry for a side whose rough corners sit inside the rounded-off real ones.
const _sideBands = [6.0, 16.0];

/// Fits a line to the boundary points near side [a]-[b], skipping the tenth at each end where corners round off.
///
/// Null when fewer points than a quarter of the side's length support it.
_Line? _fitSide(Pt a, Pt b, List<Pt> boundary) {
  final length = a.distanceTo(b);
  final u = (b - a) * (1 / length);
  for (final band in _sideBands) {
    final near = <Pt>[];
    for (final p in boundary) {
      final d = p - a;
      final t = (d.x * u.x + d.y * u.y) / length;
      final offset = (d.x * u.y - d.y * u.x).abs();
      if (offset <= band && t > 0.1 && t < 0.9) near.add(p);
    }
    if (near.length >= length / 4) return _fitLine(near);
  }
  return null;
}

typedef _Line = ({Pt point, Pt direction});

/// Total least squares line: through the centroid, along the principal axis.
_Line _fitLine(List<Pt> points) {
  final n = points.length;
  final cx = points.fold(0.0, (s, p) => s + p.x) / n;
  final cy = points.fold(0.0, (s, p) => s + p.y) / n;
  var sxx = 0.0;
  var syy = 0.0;
  var sxy = 0.0;
  for (final p in points) {
    sxx += (p.x - cx) * (p.x - cx);
    syy += (p.y - cy) * (p.y - cy);
    sxy += (p.x - cx) * (p.y - cy);
  }
  final angle = atan2(2 * sxy, sxx - syy) / 2;
  return (point: Pt(cx, cy), direction: Pt(cos(angle), sin(angle)));
}

Pt? _intersect(_Line l, _Line m) {
  final det = l.direction.x * m.direction.y - l.direction.y * m.direction.x;
  if (det.abs() < 1e-9) return null;
  final d = m.point - l.point;
  final t = (d.x * m.direction.y - d.y * m.direction.x) / det;
  return l.point + l.direction * t;
}
