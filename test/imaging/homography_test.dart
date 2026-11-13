import 'package:flutter_test/flutter_test.dart';
import 'package:pagescan/imaging/homography.dart';

void main() {
  const rect = [(0.0, 0.0), (100.0, 0.0), (100.0, 200.0), (0.0, 200.0)];
  const quad = [(30.0, 10.0), (380.0, 60.0), (300.0, 290.0), (50.0, 240.0)];

  void expectPoint((double, double) actual, (double, double) expected) {
    expect(actual.$1, closeTo(expected.$1, 1e-6));
    expect(actual.$2, closeTo(expected.$2, 1e-6));
  }

  test('maps each source corner onto its destination corner', () {
    final h = Homography.between(rect, quad);
    for (var i = 0; i < 4; i++) {
      expectPoint(h.apply(rect[i].$1, rect[i].$2), quad[i]);
    }
  });

  test('maps the rectangle centre to the intersection of the diagonals', () {
    final h = Homography.between(rect, quad);
    // Lines TL-BR and TR-BL; a bilinear (non-projective) map would hit their average instead.
    final (x1, y1) = quad[0];
    final (x2, y2) = quad[2];
    final (x3, y3) = quad[1];
    final (x4, y4) = quad[3];
    final d = (x1 - x2) * (y3 - y4) - (y1 - y2) * (x3 - x4);
    final a = x1 * y2 - y1 * x2;
    final b = x3 * y4 - y3 * x4;
    final cross = (
      (a * (x3 - x4) - (x1 - x2) * b) / d,
      (a * (y3 - y4) - (y1 - y2) * b) / d,
    );
    expectPoint(h.apply(50, 100), cross);
  });

  test('round-trips through the inverse mapping', () {
    final forward = Homography.between(rect, quad);
    final back = Homography.between(quad, rect);
    final (x, y) = forward.apply(17, 143);
    expectPoint(back.apply(x, y), (17, 143));
  });

  test('rejects degenerate points', () {
    expect(
      () => Homography.between(rect, const [
        (0.0, 0.0),
        (1.0, 1.0),
        (2.0, 2.0),
        (3.0, 3.0),
      ]),
      throwsArgumentError,
    );
  });
}
