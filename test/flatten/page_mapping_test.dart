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

  test('the top edge is spaced by arc length along its curve', () {
    final outline = PageOutline(
      Corners.inset(0.1),
      top: const [NormPoint(0.3, 0.02), NormPoint(0.7, 0.16)],
    );
    final map = PageMapping(outline, 1000, 1000);
    final curve = [
      for (final p in outline.sideCurve(Side.top, samplesPerSpan: 256))
        (p.x * 1000, p.y * 1000),
    ];
    for (var t = 0.0; t <= 1.0; t += 0.05) {
      expect(map.apply(t, 0), _near(_alongPolyline(curve, t), 0.5));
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
      // The stricter model check may reject it first; either way it must not flatten.
      expect(() => checkOutline(outline), throwsArgumentError);
    });

    test('rejects a left curve that crosses the right side', () {
      final outline = PageOutline(
        Corners.inset(0.2),
        left: const [NormPoint(0.95, 0.5)],
      );
      expect(() => checkOutline(outline), throwsArgumentError);
    });

    test('rejects a top curve that crosses the right side', () {
      final outline = PageOutline(
        Corners.inset(0.1),
        top: const [NormPoint(0.8, 0.13)],
        right: const [NormPoint(0.85, 0.12)],
      );
      expect(
        () => checkOutline(outline),
        throwsA(_invalid('folds over itself')),
      );
    });

    test('rejects a hook smaller than a coarse grid cell near a corner', () {
      final outline = PageOutline(
        Corners.inset(0.1),
        top: const [NormPoint(0.895, 0.13)],
      );
      expect(
        () => checkOutline(outline),
        throwsA(_invalid('folds over itself')),
      );
    });

    test('rejects a fold a 32-cell grid misses', () {
      final outline = PageOutline(
        const Corners(
          topLeft: NormPoint(0.0510, 0.0233),
          topRight: NormPoint(0.9203, 0.1683),
          bottomRight: NormPoint(0.9170, 0.9467),
          bottomLeft: NormPoint(0.1468, 0.9227),
        ),
        left: const [NormPoint(0.2942, 0.8096)],
      );
      expect(
        () => checkOutline(outline),
        throwsA(_invalid('folds over itself')),
      );
    });

    test('accepts 200 random moderate curls and a full-frame page', () {
      final random = math.Random(3);
      double jitter(double r) => (random.nextDouble() * 2 - 1) * r;
      for (var i = 0; i < 200; i++) {
        final c = [
          for (final (x, y) in [(0.1, 0.1), (0.9, 0.1), (0.9, 0.9), (0.1, 0.9)])
            NormPoint(x + jitter(0.03), y + jitter(0.03)),
        ];
        final corners = Corners(
          topLeft: c[0],
          topRight: c[1],
          bottomRight: c[2],
          bottomLeft: c[3],
        );
        List<NormPoint> bend(int side) {
          final a = c[side];
          final b = c[(side + 1) % 4];
          // Inward normal of a clockwise side, with y pointing down.
          final nx = -(b.y - a.y);
          final ny = b.x - a.x;
          final bulge = -0.05 + random.nextDouble() * 0.2;
          final count = random.nextInt(4);
          return [
            for (var k = 1; k <= count; k++)
              NormPoint(
                a.x +
                    (b.x - a.x) * k / (count + 1) +
                    nx * bulge * math.sin(math.pi * k / (count + 1)),
                a.y +
                    (b.y - a.y) * k / (count + 1) +
                    ny * bulge * math.sin(math.pi * k / (count + 1)),
              ),
          ];
        }

        final outline = PageOutline(
          corners,
          top: bend(0),
          right: bend(1),
          bottom: bend(2),
          left: bend(3),
        );
        expect(
          () => checkOutline(outline),
          returnsNormally,
          reason: '$outline',
        );
      }
      expect(
        () => checkOutline(PageOutline(Corners.inset(0))),
        returnsNormally,
      );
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

Point2 _alongPolyline(List<Point2> line, double t) {
  double dist(Point2 a, Point2 b) =>
      math.sqrt(math.pow(b.$1 - a.$1, 2) + math.pow(b.$2 - a.$2, 2));
  var total = 0.0;
  for (var i = 1; i < line.length; i++) {
    total += dist(line[i - 1], line[i]);
  }
  var left = t * total;
  for (var i = 1; i < line.length; i++) {
    final d = dist(line[i - 1], line[i]);
    if (left <= d) {
      final f = d == 0 ? 0.0 : left / d;
      return (
        line[i - 1].$1 + (line[i].$1 - line[i - 1].$1) * f,
        line[i - 1].$2 + (line[i].$2 - line[i - 1].$2) * f,
      );
    }
    left -= d;
  }
  return line.last;
}
