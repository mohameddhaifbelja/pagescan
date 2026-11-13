import 'package:flutter_test/flutter_test.dart';
import 'package:pagescan/detect/polygon.dart';

void main() {
  group('convexHull', () {
    test('drops interior and collinear points and winds clockwise', () {
      final hull = convexHull(const [
        Pt(0, 0),
        Pt(5, 0),
        Pt(10, 0),
        Pt(10, 10),
        Pt(0, 10),
        Pt(4, 6),
      ]);
      expect(hull, hasLength(4));
      expect(hull.toSet(), {
        const Pt(0, 0),
        const Pt(10, 0),
        const Pt(10, 10),
        const Pt(0, 10),
      });
      expect(polygonArea(hull), 100);
    });
  });

  test('polygonArea is negative for counter-clockwise winding', () {
    expect(polygonArea(const [Pt(0, 0), Pt(0, 4), Pt(3, 0)]), -6);
  });

  group('reduceToQuad', () {
    test('keeps the four corners of a square with a cut corner', () {
      const square = [
        Pt(0, 0),
        Pt(100, 0),
        Pt(100, 98),
        Pt(98, 100),
        Pt(0, 100),
      ];
      final quad = reduceToQuad(square)!;
      expect(quad, hasLength(4));
      expect(quad, containsAll(const [Pt(0, 0), Pt(100, 0), Pt(0, 100)]));
    });

    test('gives null for a triangle', () {
      expect(reduceToQuad(const [Pt(0, 0), Pt(1, 0), Pt(0, 1)]), isNull);
    });
  });

  test('startAtTopLeft rotates without reordering', () {
    const quad = [Pt(10, 10), Pt(0, 10), Pt(0, 0), Pt(10, 0)];
    expect(startAtTopLeft(quad), const [
      Pt(0, 0),
      Pt(10, 0),
      Pt(10, 10),
      Pt(0, 10),
    ]);
  });

  test('cornerAnglesDeg measures a rectangle at right angles', () {
    final angles = cornerAnglesDeg(const [
      Pt(0, 0),
      Pt(4, 0),
      Pt(4, 2),
      Pt(0, 2),
    ]);
    expect(angles, everyElement(closeTo(90, 1e-9)));
  });

  test('sampleCurve through two points is the straight segment', () {
    final curve = sampleCurve(const [Pt(0, 0), Pt(8, 4)], samplesPerSpan: 4);
    expect(curve, hasLength(5));
    expect(curve[2].x, closeTo(4, 1e-9));
    expect(curve[2].y, closeTo(2, 1e-9));
  });

  group('distanceToPolyline', () {
    const polyline = [Pt(0, 0), Pt(10, 0), Pt(10, 10)];

    test('measures to the nearest segment', () {
      expect(distanceToPolyline(const Pt(5, 3), polyline), closeTo(3, 1e-9));
      expect(distanceToPolyline(const Pt(13, 6), polyline), closeTo(3, 1e-9));
    });

    test('measures past an end to the end point', () {
      expect(distanceToPolyline(const Pt(-3, -4), polyline), closeTo(5, 1e-9));
    });
  });
}
