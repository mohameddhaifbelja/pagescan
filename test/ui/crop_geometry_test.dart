import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:pagescan/core/model/norm_point.dart';
import 'package:pagescan/ui/crop_geometry.dart';

void main() {
  group('fitImageRect', () {
    test('letterboxes a wide image in a tall box', () {
      expect(
        fitImageRect(const Size(400, 200), const Size(100, 300)),
        const Rect.fromLTWH(0, 125, 100, 50),
      );
    });

    test('pillarboxes a tall image in a wide box', () {
      expect(
        fitImageRect(const Size(300, 600), const Size(400, 200)),
        const Rect.fromLTWH(150, 0, 100, 200),
      );
    });

    test('fills a box of the same aspect ratio', () {
      expect(
        fitImageRect(const Size(4000, 3000), const Size(400, 300)),
        const Rect.fromLTWH(0, 0, 400, 300),
      );
    });
  });

  group('coordinate mapping', () {
    const rect = Rect.fromLTWH(150, 0, 100, 200);

    test('maps a normalized point into the fitted rect', () {
      expect(
        normToDisplay(const NormPoint(0.5, 0.25), rect),
        const Offset(200, 50),
      );
    });

    test('maps a display offset back to the same normalized point', () {
      expect(
        displayToNorm(const Offset(200, 50), rect),
        const NormPoint(0.5, 0.25),
      );
    });

    test('clamps offsets in the pillarbox bars to the image edge', () {
      expect(displayToNorm(const Offset(10, -30), rect), const NormPoint(0, 0));
      expect(
        displayToNorm(const Offset(390, 500), rect),
        const NormPoint(1, 1),
      );
    });
  });

  group('nearestHandle', () {
    const handles = [Offset(0, 0), Offset(100, 0), Offset(100, 100)];

    test('picks the closest handle within the radius', () {
      expect(nearestHandle(handles, const Offset(90, 20), 40), 1);
    });

    test('returns null when every handle is beyond the radius', () {
      expect(nearestHandle(handles, const Offset(50, 50), 40), isNull);
    });
  });

  group('loupeCenter', () {
    const area = Size(400, 600);

    test('sits in the top-right corner while the finger is on the left', () {
      expect(
        loupeCenter(area, const Offset(50, 40), 120),
        const Offset(332, 68),
      );
    });

    test('sits in the top-left corner while the finger is on the right', () {
      expect(
        loupeCenter(area, const Offset(350, 40), 120),
        const Offset(68, 68),
      );
    });
  });
}
