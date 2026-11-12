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

  test('refineQuad moves rounded-off corners back to where the sides meet', () {
    final boundary = [
      for (var t = 0.0; t <= 100; t += 1) ...[
        Point<double>(t, 0),
        Point<double>(100, t),
        Point<double>(t, 100),
        Point<double>(0, t),
      ],
    ];
    const rough = [
      Point<double>(4, 4),
      Point<double>(96, 4),
      Point<double>(96, 96),
      Point<double>(4, 96),
    ];
    final refined = refineQuad(rough, boundary);
    const exact = [
      Point<double>(0, 0),
      Point<double>(100, 0),
      Point<double>(100, 100),
      Point<double>(0, 100),
    ];
    for (var i = 0; i < 4; i++) {
      expect(refined[i].distanceTo(exact[i]), lessThan(1e-9));
    }
  });

  test('cornerAnglesDeg of a square are all 90', () {
    for (final a in cornerAnglesDeg(square)) {
      expect(a, closeTo(90, 1e-9));
    }
  });
}
