import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:pagescan/core/model/corners.dart';
import 'package:pagescan/core/model/norm_point.dart';
import 'package:pagescan/core/model/page_outline.dart';
import 'package:pagescan/flatten/page_mapping.dart';
import 'package:pagescan/imaging/homography.dart';

const _w = 1000;
const _h = 800;

final _quad = Corners(
  topLeft: const NormPoint(0.1, 0.15),
  topRight: const NormPoint(0.85, 0.05),
  bottomRight: const NormPoint(0.95, 0.9),
  bottomLeft: const NormPoint(0.05, 0.8),
);

Matcher _near(Point2 p, [double tol = 1e-6]) => predicate<Point2>(
  (q) => (q.$1 - p.$1).abs() < tol && (q.$2 - p.$2).abs() < tol,
  'within $tol of $p',
);

Point2 _px(NormPoint p) => (p.x * _w, p.y * _h);

void main() {
  test('a straight outline maps exactly like the corner homography', () {
    final map = PageMapping(PageOutline(_quad), _w, _h);
    final h = Homography.between(
      const [(0.0, 0.0), (1.0, 0.0), (1.0, 1.0), (0.0, 1.0)],
      [for (final p in _quad.asList) _px(p)],
    );
    for (final (u, v) in [(0.0, 0.0), (0.3, 0.7), (0.5, 0.5), (1.0, 0.2)]) {
      expect(map.apply(u, v), _near(h.apply(u, v)));
    }
  });

  test('every curved side lands exactly on its rectangle edge', () {
    final outline = PageOutline(
      _quad,
      top: const [NormPoint(0.3, 0.02), NormPoint(0.6, 0.0)],
      right: const [NormPoint(0.93, 0.5)],
      bottom: const [NormPoint(0.7, 0.95), NormPoint(0.5, 0.92)],
      left: const [NormPoint(0.02, 0.6), NormPoint(0.03, 0.4)],
    );
    final map = PageMapping(outline, _w, _h);
    for (final side in Side.values) {
      final curve = [
        for (final p in outline.sideCurve(side, samplesPerSpan: 64)) _px(p),
      ];
      final edge = [for (var i = 0; i <= 40; i++) i / 40];
      final mapped = [
        for (final t in edge)
          switch (side) {
            Side.top => map.apply(t, 0),
            Side.right => map.apply(1, t),
            Side.bottom => map.apply(1 - t, 1),
            Side.left => map.apply(0, 1 - t),
          },
      ];
      for (final p in mapped) {
        expect(
          _distanceToPolyline(p, curve),
          lessThan(0.1),
          reason: '$side edge point $p off its curve',
        );
      }
      expect(mapped.first, _near(curve.first));
      expect(mapped.last, _near(curve.last));
    }
  });

  group('checkOutline', () {
    test('rejects a non-convex outline', () {
      final bowTie = Corners(
        topLeft: const NormPoint(0.1, 0.1),
        topRight: const NormPoint(0.9, 0.9),
        bottomRight: const NormPoint(0.9, 0.1),
        bottomLeft: const NormPoint(0.1, 0.9),
      );
      expect(
        () => checkOutline(PageOutline(bowTie)),
        throwsA(_invalid('not a valid')),
      );
    });

    test('rejects a side point outside the image', () {
      final outline = PageOutline(_quad, top: const [NormPoint(0.5, -0.1)]);
      expect(() => checkOutline(outline), throwsA(_invalid('not a valid')));
    });

    test('rejects a top curve that crosses the bottom side', () {
      final outline = PageOutline(
        Corners.inset(0.2),
        top: const [NormPoint(0.5, 0.95)],
      );
      expect(outline.isValid, isTrue);
      expect(() => checkOutline(outline), throwsA(_invalid('crosses')));
    });

    test('rejects a left curve that crosses the right side', () {
      final outline = PageOutline(
        Corners.inset(0.2),
        left: const [NormPoint(0.95, 0.5)],
      );
      expect(() => checkOutline(outline), throwsA(_invalid('crosses')));
    });

    test('accepts 3 points bending every side', () {
      final outline = PageOutline(
        Corners.inset(0.1),
        top: const [
          NormPoint(0.3, 0.08),
          NormPoint(0.5, 0.06),
          NormPoint(0.7, 0.08),
        ],
        right: const [
          NormPoint(0.92, 0.3),
          NormPoint(0.93, 0.5),
          NormPoint(0.92, 0.7),
        ],
        bottom: const [
          NormPoint(0.7, 0.92),
          NormPoint(0.5, 0.94),
          NormPoint(0.3, 0.92),
        ],
        left: const [
          NormPoint(0.08, 0.7),
          NormPoint(0.07, 0.5),
          NormPoint(0.08, 0.3),
        ],
      );
      expect(() => checkOutline(outline), returnsNormally);
    });
  });
}

Matcher _invalid(String why) =>
    isA<ArgumentError>().having((e) => e.message, 'message', contains(why));

double _distanceToPolyline(Point2 p, List<Point2> line) {
  var best = double.infinity;
  for (var i = 0; i + 1 < line.length; i++) {
    final (ax, ay) = line[i];
    final (bx, by) = line[i + 1];
    final dx = bx - ax;
    final dy = by - ay;
    final len2 = dx * dx + dy * dy;
    final t = len2 == 0
        ? 0.0
        : (((p.$1 - ax) * dx + (p.$2 - ay) * dy) / len2).clamp(0.0, 1.0);
    final ex = ax + t * dx - p.$1;
    final ey = ay + t * dy - p.$2;
    final d = ex * ex + ey * ey;
    if (d < best) best = d;
  }
  return math.sqrt(best);
}
