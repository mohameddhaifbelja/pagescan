import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:pagescan/imaging/corner_geometry.dart';

void main() {
  const square = [
    Point<double>(0, 0),
    Point<double>(1, 0),
    Point<double>(1, 1),
    Point<double>(0, 1),
  ];

  group('convexHull', () {
    test('drops interior and collinear points', () {
      final hull = convexHull([
        ...square,
        const Point<double>(0.5, 0.5),
        const Point<double>(0.5, 0),
        const Point<double>(0.2, 0.7),
      ]);
      expect(hull.toSet(), square.toSet());
    });

    test('winds clockwise on screen, so the area is positive', () {
      expect(polygonArea(convexHull(square.reversed.toList())), 1);
    });
  });

  test('polygonArea of a right triangle is half the legs product', () {
    final area = polygonArea(const [
      Point<double>(0, 0),
      Point<double>(0.4, 0),
      Point<double>(0, 0.5),
    ]);
    expect(area.abs(), closeTo(0.1, 1e-12));
  });

  group('reduceToQuad', () {
    test('keeps the corners of an octagon with clipped corners', () {
      const clipped = [
        Point<double>(0.01, 0),
        Point<double>(0.99, 0),
        Point<double>(1, 0.01),
        Point<double>(1, 0.99),
        Point<double>(0.99, 1),
        Point<double>(0.01, 1),
        Point<double>(0, 0.99),
        Point<double>(0, 0.01),
      ];
      final quad = reduceToQuad(clipped);
      expect(quad, hasLength(4));
      expect(polygonArea(quad!), greaterThan(0.97));
    });

    test('returns a quad unchanged', () {
      expect(reduceToQuad(square), square);
    });

    test('returns null below four points', () {
      expect(reduceToQuad(square.take(3).toList()), isNull);
    });
  });

  group('refineQuad', () {
    const exact = [
      Point<double>(0, 0),
      Point<double>(100, 0),
      Point<double>(100, 100),
      Point<double>(0, 100),
    ];

    /// Outline of the 100 px square with corners rounded to radius 12, one point per pixel.
    final rounded = [
      for (var t = 12.0; t <= 88; t += 1) ...[
        Point<double>(t, 0),
        Point<double>(100, t),
        Point<double>(t, 100),
        Point<double>(0, t),
      ],
      for (final c in const [
        Point<double>(12, 12),
        Point<double>(88, 12),
        Point<double>(88, 88),
        Point<double>(12, 88),
      ])
        for (var a = 0.0; a < 2 * pi; a += 0.1)
          if ((cos(a) > 0) == (c.x > 50) && (sin(a) > 0) == (c.y > 50))
            c + Point<double>(12 * cos(a), 12 * sin(a)),
    ];

    void expectExact(List<Point<double>>? refined) {
      expect(refined, isNotNull);
      for (var i = 0; i < 4; i++) {
        expect(refined![i].distanceTo(exact[i]), lessThan(1e-9));
      }
    }

    test('moves rounded-off corners back to where the sides meet', () {
      const rough = [
        Point<double>(3.5, 3.5),
        Point<double>(96.5, 3.5),
        Point<double>(96.5, 96.5),
        Point<double>(3.5, 96.5),
      ];
      expectExact(refineQuad(rough, rounded));
    });

    test('finds a side lying well inside its rough corners', () {
      const rough = [
        Point<double>(3.5, 3.5),
        Point<double>(96.5, 3.5),
        Point<double>(96, 88),
        Point<double>(4, 88),
      ];
      expectExact(refineQuad(rough, rounded));
    });

    test('returns null when the outline does not support a side', () {
      final noBottom = [
        for (final p in rounded)
          if (p.y < 60) p,
      ];
      const rough = [
        Point<double>(3.5, 3.5),
        Point<double>(96.5, 3.5),
        Point<double>(96.5, 96.5),
        Point<double>(3.5, 96.5),
      ];
      expect(refineQuad(rough, noBottom), isNull);
    });

    test('returns null when two adjacent sides are parallel', () {
      final line = [for (var t = 0.0; t <= 100; t += 1) Point<double>(t, 0)];
      const rough = [
        Point<double>(0, 0),
        Point<double>(50, 0),
        Point<double>(100, 0),
        Point<double>(50, 0.001),
      ];
      expect(refineQuad(rough, line), isNull);
    });
  });

  test('cornerAnglesDeg of a square are all 90', () {
    for (final a in cornerAnglesDeg(square)) {
      expect(a, closeTo(90, 1e-9));
    }
  });
}
