import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:pagescan/core/model/norm_point.dart';
import 'package:pagescan/ui/camera/frame_geometry.dart';

void main() {
  const square = Size(300, 300);

  Offset map(NormPoint p, int turns, {Size shown = square}) =>
      frameToView(p, quarterTurns: turns, shown: shown, view: square);

  test('an upright frame filling the view maps by scaling only', () {
    expect(map(const NormPoint(0.25, 0.5), 0), const Offset(75, 150));
  });

  test(
    'a sensor turned a quarter clockwise puts the frame top-left at the view top-right',
    () {
      expect(map(const NormPoint(0, 0), 1), const Offset(300, 0));
      expect(map(const NormPoint(1, 0), 1), const Offset(300, 300));
      expect(map(const NormPoint(0, 1), 1), const Offset(0, 0));
    },
  );

  test('half and three quarter turns rotate the frame corners', () {
    expect(map(const NormPoint(0, 0), 2), const Offset(300, 300));
    expect(map(const NormPoint(0, 0), 3), const Offset(0, 300));
    expect(map(const NormPoint(1, 0), 3), const Offset(0, 0));
  });

  test(
    'a taller preview covering the view is cropped evenly top and bottom',
    () {
      const tall = Size(300, 400);

      expect(
        map(const NormPoint(0.5, 0), 0, shown: tall),
        const Offset(150, -50),
      );
      expect(
        map(const NormPoint(0.5, 0.5), 0, shown: tall),
        const Offset(150, 150),
      );
      expect(
        map(const NormPoint(1, 1), 0, shown: tall),
        const Offset(300, 350),
      );
    },
  );

  test('a small preview is scaled up until it covers the view', () {
    const small = Size(30, 60);

    expect(map(const NormPoint(0, 0), 0, shown: small), const Offset(0, -150));
    expect(map(const NormPoint(1, 1), 0, shown: small), const Offset(300, 450));
  });
}
