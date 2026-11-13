import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:pagescan/detect/polygon.dart';
import 'package:pagescan/detect/side_fit.dart';

const _a = Pt(100, 100);
const _b = Pt(500, 100);

/// Boundary points along side a-b, [offset] pixels off the chord at each fraction t (positive is up here).
List<Pt> _boundary(double Function(double t) offset, {double step = 0.002}) => [
  for (var t = 0.0; t <= 1; t += step)
    Pt(_a.x + (_b.x - _a.x) * t, _a.y - offset(t)),
];

/// Worst distance from the boundary to the side curve the fit describes.
double _worstGap(List<Pt> controls, List<Pt> boundary) {
  final curve = sampleCurve([_a, ...controls, _b], samplesPerSpan: 16);
  return boundary.map((p) => distanceToPolyline(p, curve)).reduce(max);
}

void main() {
  test('keeps a straight side straight', () {
    expect(fitSide(_a, _b, _boundary((t) => 0)), isEmpty);
  });

  test('keeps a side straight when it wobbles by a pixel', () {
    expect(fitSide(_a, _b, _boundary((t) => sin(t * 40))), isEmpty);
  });

  test(
    'bends a side bowed 4% of its length with one point near its middle',
    () {
      final boundary = _boundary((t) => 16 * sin(pi * t));
      final controls = fitSide(_a, _b, boundary)!;
      expect(controls, hasLength(1));
      expect(controls.single.x, closeTo(300, 2));
      expect(controls.single.y, closeTo(84, 1.5));
      expect(_worstGap(controls, boundary), lessThan(4.5));
    },
  );

  test('bends an inward bow too', () {
    final controls = fitSide(_a, _b, _boundary((t) => -16 * sin(pi * t)))!;
    expect(controls.single.y, closeTo(116, 1.5));
  });

  test('uses more points for an S-shaped curl', () {
    final boundary = _boundary((t) => 14 * sin(2 * pi * t));
    final controls = fitSide(_a, _b, boundary)!;
    expect(controls.length, inInclusiveRange(2, 3));
    expect(_worstGap(controls, boundary), lessThan(4.5));
  });

  test('never uses more than three points', () {
    final controls = fitSide(_a, _b, _boundary((t) => 12 * sin(5 * pi * t)))!;
    expect(controls, hasLength(3));
  });

  test('gives null when the boundary leaves most of the side untraced', () {
    final boundary = _boundary((t) => 0).where((p) => p.x < 220).toList();
    expect(fitSide(_a, _b, boundary), isNull);
  });

  test('bends a side bowed 11.75% of its length, gives null at 16%', () {
    expect(fitSide(_a, _b, _boundary((t) => 47 * sin(pi * t))), isNotEmpty);
    expect(fitSide(_a, _b, _boundary((t) => 64 * sin(pi * t))), isNull);
  });

  test('fits a side traced along 65% of it, gives null at 55%', () {
    List<Pt> traced(double share) =>
        _boundary((t) => 0).where((p) => p.x <= 100 + 400 * share).toList();
    expect(fitSide(_a, _b, traced(0.65)), isEmpty);
    expect(fitSide(_a, _b, traced(0.55)), isNull);
  });

  test('gives null when the side bows further than a page edge would', () {
    expect(fitSide(_a, _b, _boundary((t) => 120 * sin(pi * t))), isNull);
  });

  group('sideLine', () {
    test('follows a straight boundary the corners sit off', () {
      final (from, to) = sideLine(_a, _b, _boundary((t) => 3 - 5 * t))!;
      expect(from.y, closeTo(97, 0.2));
      expect(to.y, closeTo(102, 0.2));
      expect(from.x, closeTo(_a.x, 1e-9));
    });

    test('gives null for a bowed boundary', () {
      expect(sideLine(_a, _b, _boundary((t) => 16 * sin(pi * t))), isNull);
    });

    test('gives null for an untraced side', () {
      expect(sideLine(_a, _b, const []), isNull);
    });
  });

  test('ignores boundary points lying past the side ends', () {
    final boundary = [
      ..._boundary((t) => 0),
      for (var y = 100.0; y < 400; y += 2) Pt(_a.x, y),
      for (var y = 100.0; y < 400; y += 2) Pt(_b.x, y),
    ];
    expect(fitSide(_a, _b, boundary), isEmpty);
  });
}
