import 'dart:math';
import 'dart:typed_data';

import '../core/model/corners.dart';
import '../core/model/norm_point.dart';
import '../core/model/page_outline.dart';
import 'polygon.dart';
import 'side_fit.dart';

/// A page must cover this share of the image.
const _minAreaShare = 0.1;

/// Every corner angle of a page lies in this range, in degrees.
const _minAngle = 40.0;
const _maxAngle = 140.0;

/// A side whose ends lie this close to the same image edge is where the frame cut the page.
const _borderPx = 3.0;

/// Each side's edge support must beat the clutter beside it by this share of its length.
const _minEvidence = 0.5;

/// Distances, in pixels, of the parallel probes that measure clutter beside a side.
const _clutterProbes = [5.0, 9.0];

/// A boundary point this close to a straight side's line runs along it.
const _onLinePx = 2.0;

/// How far past the hull corner, as a share of the side, the straight run may extend.
const _cornerSearchShare = 0.1;

/// A nested page must cover this share of the frame, so a note, table or sunlit patch on the page never wins; midway between the largest such object (0.176) and the smallest page on a desk (0.251) in the synthetic scenes.
const _minNestedFrameShare = 0.215;

/// How much brighter, in grey levels, a nested page must be than the ring around it to count as a page on a desk.
const _brighterBy = 30;

/// A nested page keeps this share of the outer page's size away from its sides, so a lit part of the page is not taken for a page on it.
const _nestedMarginShare = 0.05;

/// Points sampled along the middle of each nested side.
const _sideSamples = 13;

/// How far either side of a nested page's side its brightness is sampled.
const _sideProbePx = 6.0;

/// The share of a side at each end left out of its support, where corners round off.
const _cornerTrim = 0.08;

/// A binary edge map of the working image; a nonzero byte marks an edge pixel.
class EdgeMap {
  EdgeMap(this.pixels, this.width, this.height) {
    if (pixels.length != width * height) {
      throw ArgumentError('${pixels.length} bytes for a ${width}x$height map');
    }
  }

  final Uint8List pixels;
  final int width;
  final int height;

  /// True when an edge pixel lies within one pixel of [p].
  bool hasEdgeNear(Pt p) {
    final cx = p.x.round();
    final cy = p.y.round();
    for (var y = max(cy - 1, 0); y <= min(cy + 1, height - 1); y++) {
      for (var x = max(cx - 1, 0); x <= min(cx + 1, width - 1); x++) {
        if (pixels[y * width + x] != 0) return true;
      }
    }
    return false;
  }
}

/// A page in the working image: corners clockwise from the top-left, each side's control points, and its score.
class PageFit {
  const PageFit(this.corners, this.sides, this.score);

  final List<Pt> corners;
  final List<List<Pt>> sides;
  final double score;

  /// The outline normalised to a [width] by [height] image.
  PageOutline toOutline(int width, int height) {
    NormPoint norm(Pt p) => NormPoint(p.x / width, p.y / height);
    final [tl, tr, br, bl] = corners.map(norm).toList();
    final [top, right, bottom, left] = [
      for (final side in sides) side.map(norm).toList(),
    ];
    return PageOutline(
      Corners(topLeft: tl, topRight: tr, bottomRight: br, bottomLeft: bl),
      top: top,
      right: right,
      bottom: bottom,
      left: left,
    );
  }
}

/// The best-scoring page among traced [boundaries], or null when none looks like a page.
///
/// A large page lying well inside it and clearly brighter along every side wins instead: a page on a desk.
PageFit? bestPageFit(
  Iterable<List<Pt>> boundaries,
  EdgeMap edges,
  Uint8List gray,
) {
  final fits = [for (final boundary in boundaries) ?fitPage(boundary, edges)]
    ..sort((a, b) => b.score.compareTo(a.score));
  if (fits.isEmpty) return null;
  var best = fits.first;
  for (final inner in fits.skip(1)) {
    if (_liesOn(inner, best, gray, edges)) best = inner;
  }
  return best;
}

/// True when [inner] covers [_minNestedFrameShare] of the frame, sits well inside [outer], every side of it is [_brighterBy] brighter within than without, and within it is [_brighterBy] brighter than just inside the second-darkest side of [outer].
bool _liesOn(PageFit inner, PageFit outer, Uint8List gray, EdgeMap frame) {
  final (a, b) = (inner.corners, outer.corners);
  final width = frame.width;
  if (polygonArea(a) < _minNestedFrameShare * width * frame.height) {
    return false;
  }
  final margin = _nestedMarginShare * sqrt(polygonArea(b));
  final rim = [...b, b.first];
  if (!a.every((p) => _inside(p, b) && distanceToPolyline(p, rim) > margin)) {
    return false;
  }
  final (contrast, within, _) = _sideBrightness(a, gray, width, both: true);
  if (contrast < _brighterBy) return false;
  // Paper with a printed band: just inside the outer outline is as bright as within the inner one. The second-darkest side lets one shadowed paper side, or one bright object along a desk side, not decide it.
  final (_, _, justInside) = _sideBrightness(b, gray, width, both: false);
  return within - justInside >= _brighterBy;
}

/// Over the middle of every side of the clockwise [quad]: the least mean of inside minus outside, the mean just inside, and the second-darkest side's mean just inside.
(double, double, double) _sideBrightness(
  List<Pt> quad,
  Uint8List gray,
  int width, {
  required bool both,
}) {
  var (least, inside) = (double.infinity, 0);
  final sides = <double>[];
  for (var i = 0; i < quad.length; i++) {
    final (from, to) = (quad[i], quad[(i + 1) % quad.length]);
    final d = to - from;
    // Corners run clockwise on screen, so this normal points into the page.
    final normal = Pt(-d.y, d.x) * (_sideProbePx / d.magnitude);
    var (sideIn, sideOut) = (0, 0);
    for (var k = 0; k < _sideSamples; k++) {
      final p = from + d * (0.2 + 0.6 * k / (_sideSamples - 1));
      sideIn += _grayAt(gray, width, p + normal);
      if (both) sideOut += _grayAt(gray, width, p - normal);
    }
    inside += sideIn;
    least = min(least, (sideIn - sideOut) / _sideSamples);
    sides.add(sideIn / _sideSamples);
  }
  sides.sort();
  return (least, inside / (_sideSamples * quad.length), sides[1]);
}

/// The grey level of the pixel nearest [p], held inside the image.
int _grayAt(Uint8List gray, int width, Pt p) {
  final x = p.x.round().clamp(0, width - 1);
  final y = p.y.round().clamp(0, gray.length ~/ width - 1);
  return gray[y * width + x];
}

/// True when [p] lies inside the clockwise convex [quad].
bool _inside(Pt p, List<Pt> quad) {
  for (var i = 0; i < quad.length; i++) {
    final (a, b) = (quad[i], quad[(i + 1) % quad.length]);
    if ((b.x - a.x) * (p.y - a.y) - (b.y - a.y) * (p.x - a.x) < 0) return false;
  }
  return true;
}

/// Fits a page to one traced [boundary]: a large, convex, page-shaped quad whose sides the [edges] support, held inside the image.
PageFit? fitPage(List<Pt> boundary, EdgeMap edges) {
  final imageArea = (edges.width * edges.height).toDouble();
  final hull = convexHull(boundary);
  if (polygonArea(hull) < _minAreaShare * imageArea) return null;
  final quad = reduceToQuad(hull);
  if (quad == null) return null;
  final rough = startAtTopLeft(quad);
  final cut = [
    for (var i = 0; i < 4; i++) _onBorder(rough[i], rough[(i + 1) % 4], edges),
  ];
  if (cut.where((c) => c).length > 1) return null;
  final lines = [
    for (var i = 0; i < 4; i++)
      cut[i]
          ? (rough[i], rough[(i + 1) % 4])
          : sideLine(rough[i], rough[(i + 1) % 4], boundary),
  ];
  final corners = [
    for (var i = 0; i < 4; i++)
      _refineCorner(rough[i], lines[(i + 3) % 4], lines[i], boundary),
  ];
  if (cornerAnglesDeg(corners).any((a) => a < _minAngle || a > _maxAngle)) {
    return null;
  }
  final sides = <List<Pt>>[];
  final evidence = <double>[];
  for (var i = 0; i < 4; i++) {
    if (cut[i]) {
      sides.add(const []);
      continue;
    }
    final (a, b) = (corners[i], corners[(i + 1) % 4]);
    final controls = fitSide(a, b, boundary);
    if (controls == null) return null;
    sides.add(controls);
    evidence.add(_evidence(sampleCurve([a, ...controls, b]), edges));
  }
  if (evidence.reduce(min) < _minEvidence) return null;
  final meanEvidence = evidence.reduce((a, b) => a + b) / evidence.length;
  Pt clamp(Pt p) => Pt(
    p.x.clamp(0, edges.width - 1).toDouble(),
    p.y.clamp(0, edges.height - 1).toDouble(),
  );
  final fit = PageFit(corners.map(clamp).toList(), [
    for (final side in sides) side.map(clamp).toList(),
  ], polygonArea(corners) / imageArea * meanEvidence);
  return fit.toOutline(edges.width, edges.height).isValid ? fit : null;
}

/// Moves a hull corner onto the straight sides meeting there: their crossing, or where the boundary leaves the one straight side.
Pt _refineCorner(
  Pt corner,
  (Pt, Pt)? before,
  (Pt, Pt)? after,
  List<Pt> boundary,
) {
  if (before != null && after != null) {
    return _intersect(before, after) ?? corner;
  }
  final line = before ?? after;
  if (line == null) return corner;
  final (p, q) = line;
  final d = q - p;
  final length = d.magnitude;
  final u = d * (1 / length);
  double along(Pt x) => (x.x - p.x) * u.x + (x.y - p.y) * u.y;
  double off(Pt x) => ((x.x - p.x) * u.y - (x.y - p.y) * u.x).abs();
  final towardEnd = along(corner) > length / 2;
  var end = along(corner);
  for (final x in boundary) {
    if (off(x) > _onLinePx) continue;
    final t = along(x);
    if ((t - end).abs() > _cornerSearchShare * length) continue;
    if (towardEnd ? t > end : t < end) end = t;
  }
  return p + u * end;
}

Pt? _intersect((Pt, Pt) l, (Pt, Pt) m) {
  final (p, r) = (l.$1, l.$2 - l.$1);
  final (q, s) = (m.$1, m.$2 - m.$1);
  final det = r.x * s.y - r.y * s.x;
  if (det.abs() < 1e-9) return null;
  final t = ((q.x - p.x) * s.y - (q.y - p.y) * s.x) / det;
  return p + r * t;
}

bool _onBorder(Pt a, Pt b, EdgeMap edges) {
  bool near(double v, double edge) => (v - edge).abs() <= _borderPx;
  final (right, bottom) = (edges.width - 1.0, edges.height - 1.0);
  return (near(a.x, 0) && near(b.x, 0)) ||
      (near(a.y, 0) && near(b.y, 0)) ||
      (near(a.x, right) && near(b.x, right)) ||
      (near(a.y, bottom) && near(b.y, bottom));
}

/// The share of [curve] lying on edges, minus the share of parallel probes on its cleaner side that do.
///
/// A page edge has the page on one side, so clutter on both sides marks texture rather than an edge.
double _evidence(List<Pt> curve, EdgeMap edges) {
  final lengths = [
    for (var i = 0; i + 1 < curve.length; i++)
      curve[i].distanceTo(curve[i + 1]),
  ];
  final total = lengths.reduce((a, b) => a + b);
  var (samples, hits, left, right) = (0, 0, 0, 0);
  var start = 0.0;
  for (var i = 0; i < lengths.length; i++) {
    final dir = (curve[i + 1] - curve[i]) * (1 / lengths[i]);
    final normal = Pt(-dir.y, dir.x);
    for (var s = 0.0; s < lengths[i]; s += 1) {
      final along = (start + s) / total;
      if (along < _cornerTrim || along > 1 - _cornerTrim) continue;
      final p = curve[i] + dir * s;
      samples++;
      if (edges.hasEdgeNear(p)) hits++;
      for (final d in _clutterProbes) {
        if (edges.hasEdgeNear(p + normal * d)) left++;
        if (edges.hasEdgeNear(p - normal * d)) right++;
      }
    }
    start += lengths[i];
  }
  if (samples == 0) return 0;
  return (hits - min(left, right) / _clutterProbes.length) / samples;
}
