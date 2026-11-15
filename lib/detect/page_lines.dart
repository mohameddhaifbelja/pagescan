import 'dart:math';

import 'package:opencv_dart/opencv_dart.dart' as cv;

import 'polygon.dart';

/// A straight line in the working image: a point on it, its unit direction, and the total length of the segments found along it.
typedef Line = ({Pt at, Pt dir, double length});

/// Only the lines with the most segment length behind them can be page sides.
const _maxLines = 30;

/// Segments shorter than this, in pixels, are text and texture.
const _minSegmentPx = 10.0;

/// Segments this close in angle and offset lie on one line.
final _sameDirection = cos(4 * pi / 180);
const _sameOffsetPx = 6.0;

/// Finds straight segments in [gray] and joins those on one line, longest lines first.
List<Line> findLines(cv.Mat gray) {
  final smooth = cv.gaussianBlur(gray, (0, 0), 1);
  final detector = cv.LineSegmentDetector();
  final (found, widths, precisions, falseAlarms) = detector.detect(smooth);
  final segments = <(Pt, Pt)>[];
  try {
    for (var i = 0; i < found.length; i++) {
      final v = found[i];
      segments.add((Pt(v.val1, v.val2), Pt(v.val3, v.val4)));
      v.dispose();
    }
  } finally {
    found.dispose();
    widths.dispose();
    precisions.dispose();
    falseAlarms.dispose();
    detector.dispose();
    smooth.dispose();
  }
  return joinSegments(segments);
}

/// Joins [segments] lying on one line, keeps those of [_minSegmentPx] or more, and returns the [_maxLines] longest lines.
List<Line> joinSegments(List<(Pt, Pt)> segments) {
  final kept = [
    for (final (a, b) in segments)
      if (a.distanceTo(b) >= _minSegmentPx) (a, b),
  ]..sort((s, t) => t.$1.distanceTo(t.$2).compareTo(s.$1.distanceTo(s.$2)));
  final lines = <Line>[];
  for (final (a, b) in kept) {
    final length = a.distanceTo(b);
    final dir = (b - a) * (1 / length);
    final i = lines.indexWhere((l) => _onLine(l, a, b, dir));
    if (i < 0) {
      lines.add((at: a, dir: dir, length: length));
    } else {
      final l = lines[i];
      lines[i] = (at: l.at, dir: l.dir, length: l.length + length);
    }
  }
  lines.sort((l, m) => m.length.compareTo(l.length));
  return lines.take(_maxLines).toList();
}

bool _onLine(Line l, Pt a, Pt b, Pt dir) =>
    (l.dir.x * dir.x + l.dir.y * dir.y).abs() > _sameDirection &&
    offsetFrom(l, a).abs() < _sameOffsetPx &&
    offsetFrom(l, b).abs() < _sameOffsetPx;

/// Signed distance of [p] from [line], positive to the left of its direction on screen.
double offsetFrom(Line line, Pt p) =>
    (p.x - line.at.x) * line.dir.y - (p.y - line.at.y) * line.dir.x;

/// Where two lines cross; null when they are parallel.
Pt? crossing(Line l, Line m) {
  final det = l.dir.x * m.dir.y - l.dir.y * m.dir.x;
  if (det.abs() < 1e-6) return null;
  final q = m.at - l.at;
  final t = (q.x * m.dir.y - q.y * m.dir.x) / det;
  return l.at + l.dir * t;
}
