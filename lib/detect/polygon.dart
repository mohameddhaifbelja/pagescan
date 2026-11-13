import 'dart:math';

import '../core/model/norm_point.dart';
import '../core/model/page_outline.dart';

/// A point in working-image pixels.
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

/// Rotates a clockwise quad so it starts at the corner nearest the image's top-left.
List<Pt> startAtTopLeft(List<Pt> quad) {
  var start = 0;
  for (var i = 1; i < quad.length; i++) {
    if (quad[i].x + quad[i].y < quad[start].x + quad[start].y) start = i;
  }
  return [
    for (var i = 0; i < quad.length; i++) quad[(start + i) % quad.length],
  ];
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

/// Samples the shared Catmull-Rom curve through pixel points; [NormPoint] only carries the coordinates.
List<Pt> sampleCurve(List<Pt> points, {int samplesPerSpan = 8}) => [
  for (final p in sampleCatmullRom([
    for (final q in points) NormPoint(q.x, q.y),
  ], samplesPerSpan: samplesPerSpan))
    Pt(p.x, p.y),
];

/// Distance from [p] to the nearest segment of [polyline].
double distanceToPolyline(Pt p, List<Pt> polyline) {
  var best = double.infinity;
  for (var i = 0; i + 1 < polyline.length; i++) {
    final a = polyline[i];
    final ab = polyline[i + 1] - a;
    final len2 = ab.x * ab.x + ab.y * ab.y;
    final t = len2 == 0
        ? 0.0
        : (((p.x - a.x) * ab.x + (p.y - a.y) * ab.y) / len2).clamp(0.0, 1.0);
    best = min(best, p.distanceTo(a + ab * t));
  }
  return best;
}
