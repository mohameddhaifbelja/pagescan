import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:pagescan/core/model/corners.dart';
import 'package:pagescan/core/model/norm_point.dart';
import 'package:pagescan/core/model/page_outline.dart';

final _square = Corners.inset(0.1);

void main() {
  group('sampleCatmullRom', () {
    test('samples two points as an evenly spaced straight line', () {
      final line = sampleCatmullRom(const [
        NormPoint(0, 0),
        NormPoint(1, 0.5),
      ], samplesPerSpan: 4);
      expect(line, hasLength(5));
      for (var i = 0; i <= 4; i++) {
        expect(line[i].x, closeTo(i / 4, 1e-12));
        expect(line[i].y, closeTo(i / 8, 1e-12));
      }
    });

    test('passes through every point at each span boundary', () {
      const points = [NormPoint(0, 0), NormPoint(0.5, 0.2), NormPoint(1, 0)];
      final curve = sampleCatmullRom(points, samplesPerSpan: 6);
      expect(curve, hasLength(13));
      expect([curve[0], curve[6], curve[12]], points);
      expect(curve[3].y, greaterThan(0.1));
    });

    test('rejects fewer than two points or no samples', () {
      expect(
        () => sampleCatmullRom(const [NormPoint(0, 0)]),
        throwsArgumentError,
      );
      expect(
        () => sampleCatmullRom(const [
          NormPoint(0, 0),
          NormPoint(1, 1),
        ], samplesPerSpan: 0),
        throwsArgumentError,
      );
    });
  });

  test('an outline built from corners is straight', () {
    final outline = PageOutline(_square);
    expect(outline.isStraight, isTrue);
    expect(Side.values.map(outline.pointsOn), everyElement(isEmpty));
  });

  test('moveCorner replaces one corner and keeps side points', () {
    final outline = PageOutline(
      _square,
    ).addSidePoint(Side.top, const NormPoint(0.5, 0.05));
    final moved = outline.moveCorner(2, const NormPoint(0.8, 0.95));
    expect(moved.corners.bottomRight, const NormPoint(0.8, 0.95));
    expect(moved.pointsOn(Side.top), outline.pointsOn(Side.top));
  });

  test('addSidePoint keeps points ordered clockwise along the side', () {
    final outline = PageOutline(_square)
        .addSidePoint(Side.top, const NormPoint(0.7, 0.1))
        .addSidePoint(Side.top, const NormPoint(0.3, 0.1))
        .addSidePoint(Side.bottom, const NormPoint(0.3, 0.9))
        .addSidePoint(Side.bottom, const NormPoint(0.7, 0.9));
    expect(outline.pointsOn(Side.top), const [
      NormPoint(0.3, 0.1),
      NormPoint(0.7, 0.1),
    ]);
    expect(outline.pointsOn(Side.bottom), const [
      NormPoint(0.7, 0.9),
      NormPoint(0.3, 0.9),
    ]);
    expect(outline.isStraight, isFalse);
  });

  test('a side rejects a fourth point', () {
    var outline = PageOutline(_square);
    for (final x in [0.2, 0.4, 0.6]) {
      outline = outline.addSidePoint(Side.left, NormPoint(0.1, x));
    }
    expect(outline.pointsOn(Side.left), hasLength(PageOutline.maxSidePoints));
    expect(
      () => outline.addSidePoint(Side.left, const NormPoint(0.1, 0.8)),
      throwsStateError,
    );
    expect(
      () => PageOutline(
        _square,
        left: const [
          NormPoint(0.1, 0.2),
          NormPoint(0.1, 0.4),
          NormPoint(0.1, 0.6),
          NormPoint(0.1, 0.8),
        ],
      ),
      throwsArgumentError,
    );
  });

  test('moveSidePoint and removeSidePoint edit one point by index', () {
    final outline = PageOutline(
      _square,
      right: const [NormPoint(0.9, 0.3), NormPoint(0.9, 0.6)],
    );
    expect(
      outline.moveSidePoint(Side.right, 1, const NormPoint(0.95, 0.6)),
      PageOutline(
        _square,
        right: const [NormPoint(0.9, 0.3), NormPoint(0.95, 0.6)],
      ),
    );
    expect(outline.removeSidePoint(Side.right, 0).pointsOn(Side.right), const [
      NormPoint(0.9, 0.6),
    ]);
    expect(() => outline.removeSidePoint(Side.top, 0), throwsRangeError);
  });

  test('sideCurve runs clockwise from corner to corner through the points', () {
    final outline = PageOutline(_square, bottom: const [NormPoint(0.5, 0.95)]);
    final bottom = outline.sideCurve(Side.bottom, samplesPerSpan: 4);
    expect(bottom.first, _square.bottomRight);
    expect(bottom[4], const NormPoint(0.5, 0.95));
    expect(bottom.last, _square.bottomLeft);
    expect(outline.sideCurve(Side.left).first, _square.bottomLeft);
  });

  test('isValid needs convex corners and every point inside the image', () {
    expect(PageOutline(_square).isValid, isTrue);
    final crossed = _square.copyWithCorner(0, const NormPoint(0.95, 0.95));
    expect(PageOutline(crossed).isValid, isFalse);
    final outside = PageOutline(_square, top: const [NormPoint(0.5, -0.01)]);
    expect(outside.isValid, isFalse);
  });

  test('survives a JSON round-trip', () {
    final outline = PageOutline(
      _square,
      top: const [NormPoint(0.5, 0.05)],
      left: const [NormPoint(0.12, 0.3), NormPoint(0.08, 0.7)],
    );
    final decoded = jsonDecode(jsonEncode(outline.toJson()));
    expect(PageOutline.fromJson(decoded as Map<String, Object?>), outline);
  });
}
