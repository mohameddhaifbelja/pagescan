import 'dart:math';
import 'dart:typed_data';

import 'page_lines.dart';
import 'polygon.dart';

/// A page covers at least this share of the image.
const _minAreaShare = 0.1;

/// Every corner angle of a page lies in this range, in degrees.
const _minAngle = 45.0;
const _maxAngle = 135.0;

/// Opposite sides lie within this angle of each other, adjacent ones further apart than 50 degrees.
final _parallel = cos(30 * pi / 180);
final _crossing = cos(50 * pi / 180);

/// Corners may lie this share of the image outside it before they are pulled onto its edge.
const _outsideShare = 0.02;

/// Colours this far apart across a side, sampled [_probePx] either side of it, mark it as an edge.
const _minContrast = 12.0;
const _probePx = 4.0;

/// The share of a side at each end left out of its support, where corners round off or are covered.
const _endTrim = 0.08;

/// The support a side lying on the image edge gets: the frame cut the page there.
const _borderSupport = 0.5;

/// A side within this many pixels of an image edge lies on it.
const _borderPx = 2.0;

/// Every third of a side not on the image edge must have at least this support: a quad that only shares the middle of a side with an edge is not a page.
const _minThirdSupport = 0.3;

/// The segments found along a side's line must add up to this share of the side: noise has no long straight runs.
const _minLineShare = 0.2;

/// The working image's colours, [channels] bytes per pixel, that page sides are judged on.
class SideEvidence {
  SideEvidence(this.pixels, this.width, this.height, this.channels) {
    if (pixels.length != width * height * channels) {
      throw ArgumentError(
        '${pixels.length} bytes for a ${width}x$height image',
      );
    }
  }

  final Uint8List pixels;
  final int width;
  final int height;
  final int channels;

  /// The share of side [a]-[b] across which the colour changes; [_borderSupport] for a side on the image edge.
  double support(Pt a, Pt b) {
    if (_onBorder(a, b)) return _borderSupport;
    final length = a.distanceTo(b);
    final d = (b - a) * (1 / length);
    final normal = Pt(-d.y, d.x) * _probePx;
    final samples = max(length ~/ 2, 6);
    final hits = [0, 0, 0];
    for (var k = 0; k < samples; k++) {
      final p =
          a +
          d * (length * (_endTrim + (1 - 2 * _endTrim) * k / (samples - 1)));
      if (_distance(p + normal, p - normal) > _minContrast) {
        hits[k * 3 ~/ samples]++;
      }
    }
    final share = (hits[0] + hits[1] + hits[2]) / samples;
    for (var t = 0; t < 3; t++) {
      final count = (t + 1) * samples ~/ 3 - t * samples ~/ 3;
      if (hits[t] < _minThirdSupport * count) return 0;
    }
    return share;
  }

  bool _onBorder(Pt a, Pt b) {
    bool near(double v, double edge) => (v - edge).abs() <= _borderPx;
    final (right, bottom) = (width - 1.0, height - 1.0);
    return (near(a.x, 0) && near(b.x, 0)) ||
        (near(a.y, 0) && near(b.y, 0)) ||
        (near(a.x, right) && near(b.x, right)) ||
        (near(a.y, bottom) && near(b.y, bottom));
  }

  double _distance(Pt p, Pt q) {
    final i = _index(p);
    final j = _index(q);
    var sum = 0;
    for (var c = 0; c < channels; c++) {
      final d = pixels[i + c] - pixels[j + c];
      sum += d * d;
    }
    return sqrt(sum);
  }

  int _index(Pt p) {
    final x = p.x.round().clamp(0, width - 1);
    final y = p.y.round().clamp(0, height - 1);
    return (y * width + x) * channels;
  }
}

/// The page among quads that pairs of [lines] and the image edges enclose, clockwise from the top-left; null when none looks like one.
List<Pt>? bestQuad(List<Line> lines, SideEvidence evidence) {
  final (w, h) = (evidence.width - 1.0, evidence.height - 1.0);
  final all = [
    ...lines,
    (at: const Pt(0, 0), dir: const Pt(1, 0), length: 0.0),
    (at: Pt(w, 0), dir: const Pt(0, 1), length: 0.0),
    (at: Pt(w, h), dir: const Pt(-1, 0), length: 0.0),
    (at: Pt(0, h), dir: const Pt(0, -1), length: 0.0),
  ];
  final n = all.length;
  final corners = [
    for (var i = 0; i < n; i++)
      [
        for (var j = 0; j < n; j++)
          i == j ? null : _corner(all[i], all[j], w, h),
      ],
  ];
  final pairs = [
    for (var i = 0; i < n; i++)
      for (var j = i + 1; j < n; j++)
        if (_dot(all[i], all[j]).abs() > _parallel) (i, j),
  ];
  final imageArea = (w + 1) * (h + 1);
  final supports = <int, double>{};
  // The support of the side on line [s] between its crossings with lines [a] and [b].
  double support(int s, int a, int b) =>
      supports[(s * n + (a < b ? a : b)) * n + (a < b ? b : a)] ??= evidence
          .support(corners[s][a]!, corners[s][b]!);
  List<Pt>? best;
  var bestScore = 0.0;
  for (var p = 0; p < pairs.length; p++) {
    for (var q = p + 1; q < pairs.length; q++) {
      final (i, j) = pairs[p];
      final (k, l) = pairs[q];
      if (i == k || i == l || j == k || j == l) continue;
      if (_dot(all[i], all[k]).abs() > _crossing) continue;
      final quad = [corners[i][k], corners[k][j], corners[j][l], corners[l][i]];
      if (quad.contains(null)) continue;
      final ring = quad.cast<Pt>();
      final area = polygonArea(ring).abs() / imageArea;
      if (area < _minAreaShare || !_isConvex(ring)) continue;
      final angles = cornerAnglesDeg(ring);
      if (angles.any((a) => a < _minAngle || a > _maxAngle)) continue;
      bool short(int s, int a, int b) =>
          s < lines.length &&
          lines[s].length <
              _minLineShare * corners[s][a]!.distanceTo(corners[s][b]!);
      if (short(k, i, j) ||
          short(j, k, l) ||
          short(l, j, i) ||
          short(i, l, k)) {
        continue;
      }
      final sides = [
        support(k, i, j),
        support(j, k, l),
        support(l, j, i),
        support(i, l, k),
      ];
      final borders = [(k, i, j), (j, k, l), (l, j, i), (i, l, k)]
          .where(
            (t) =>
                evidence._onBorder(corners[t.$1][t.$2]!, corners[t.$1][t.$3]!),
          )
          .length;
      if (borders > 1) continue;
      final weakest = sides.reduce(min);
      final mean = sides.reduce((a, b) => a + b) / 4;
      final score = sqrt(area) * pow(weakest, 3) * mean;
      if (score > bestScore) (best, bestScore) = (ring, score);
    }
  }
  if (best == null) return null;
  return startAtTopLeft(polygonArea(best) > 0 ? best : best.reversed.toList());
}

double _dot(Line l, Line m) => l.dir.x * m.dir.x + l.dir.y * m.dir.y;

/// Where [l] and [m] cross, pulled onto the [w] by [h] image; null when they cross further than [_outsideShare] outside it.
Pt? _corner(Line l, Line m, double w, double h) {
  final c = crossing(l, m);
  final (mx, my) = (_outsideShare * w, _outsideShare * h);
  if (c == null || c.x < -mx || c.x > w + mx || c.y < -my || c.y > h + my) {
    return null;
  }
  return Pt(c.x.clamp(0, w), c.y.clamp(0, h));
}

/// True when every turn of [ring] goes the same way.
bool _isConvex(List<Pt> ring) {
  var sign = 0;
  for (var i = 0; i < 4; i++) {
    final (a, b, c) = (ring[i], ring[(i + 1) % 4], ring[(i + 2) % 4]);
    final turn = (b.x - a.x) * (c.y - b.y) - (b.y - a.y) * (c.x - b.x);
    final s = turn.sign.toInt();
    if (s == 0 || (sign != 0 && s != sign)) return false;
    sign = s;
  }
  return true;
}
