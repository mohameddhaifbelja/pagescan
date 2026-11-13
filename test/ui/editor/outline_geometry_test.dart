import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pagescan/core/model/corners.dart';
import 'package:pagescan/core/model/norm_point.dart';
import 'package:pagescan/core/model/page_outline.dart';
import 'package:pagescan/ui/editor/outline_geometry.dart';

void main() {
  group('ImageFit', () {
    test('letterboxes a portrait photo left and right in a wide box', () {
      final fit = ImageFit(
        const Size(100, 200),
        const Rect.fromLTWH(0, 0, 400, 400),
      );
      expect(fit.rect, const Rect.fromLTWH(100, 0, 200, 400));
      expect(fit.toDisplay(const NormPoint(0, 0)), const Offset(100, 0));
      expect(fit.toDisplay(const NormPoint(1, 0.5)), const Offset(300, 200));
      expect(fit.toNorm(const Offset(150, 100)), const NormPoint(0.25, 0.25));
    });

    test(
      'letterboxes a landscape photo top and bottom inside an offset box',
      () {
        final fit = ImageFit(
          const Size(400, 200),
          const Rect.fromLTWH(16, 16, 200, 300),
        );
        expect(fit.rect, const Rect.fromLTWH(16, 116, 200, 100));
        expect(fit.toDisplay(const NormPoint(0.5, 1)), const Offset(116, 216));
        expect(fit.toNorm(const Offset(66, 141)), const NormPoint(0.25, 0.25));
      },
    );

    test('gives an empty rect at the centre of a box smaller than nothing', () {
      final box = const Rect.fromLTWH(0, 0, 20, 20).deflate(16);
      final fit = ImageFit(const Size(400, 200), box);
      expect(
        fit.rect,
        Rect.fromCenter(center: box.center, width: 0, height: 0),
      );
      expect(fit.toNorm(const Offset(3, 3)), const NormPoint(0, 0));
    });

    test('clamps a display offset outside the photo to its edge', () {
      final fit = ImageFit(
        const Size(400, 200),
        const Rect.fromLTWH(0, 0, 200, 300),
      );
      expect(fit.toNorm(const Offset(-20, 400)), const NormPoint(0, 1));
    });
  });

  group('handlesOf', () {
    test(
      'gives four corners and a ghost at the middle of every straight side',
      () {
        final outline = PageOutline(Corners.inset(0.2));
        expect(handlesOf(outline), [
          (const CornerHandle(0), const NormPoint(0.2, 0.2)),
          (const CornerHandle(1), const NormPoint(0.8, 0.2)),
          (const CornerHandle(2), const NormPoint(0.8, 0.8)),
          (const CornerHandle(3), const NormPoint(0.2, 0.8)),
          (const GhostHandle(Side.top), const NormPoint(0.5, 0.2)),
          (const GhostHandle(Side.right), const NormPoint(0.8, 0.5)),
          (const GhostHandle(Side.bottom), const NormPoint(0.5, 0.8)),
          (const GhostHandle(Side.left), const NormPoint(0.2, 0.5)),
        ]);
      },
    );

    test('replaces the ghost with the side points of a bent side', () {
      final outline = PageOutline(
        Corners.inset(0.2),
        top: const [NormPoint(0.4, 0.1), NormPoint(0.6, 0.15)],
      );
      final handles = handlesOf(outline).map((h) => h.$1);
      expect(handles, contains(const SidePointHandle(Side.top, 0)));
      expect(handles, contains(const SidePointHandle(Side.top, 1)));
      expect(handles, isNot(contains(const GhostHandle(Side.top))));
      expect(handles, contains(const GhostHandle(Side.left)));
    });
  });

  group('dragHandle', () {
    final outline = PageOutline(
      Corners.inset(0.2),
      right: const [NormPoint(0.9, 0.5)],
    );

    test('moves a corner', () {
      final r = dragHandle(
        outline,
        const CornerHandle(1),
        const NormPoint(0.7, 0.1),
      );
      expect(r.outline, outline.moveCorner(1, const NormPoint(0.7, 0.1)));
      expect(r.handle, const CornerHandle(1));
    });

    test('moves a side point', () {
      final r = dragHandle(
        outline,
        const SidePointHandle(Side.right, 0),
        const NormPoint(0.95, 0.4),
      );
      expect(r.outline.pointsOn(Side.right), [const NormPoint(0.95, 0.4)]);
    });

    test('turns a ghost into the side point it now drags', () {
      final r = dragHandle(
        outline,
        const GhostHandle(Side.top),
        const NormPoint(0.5, 0.1),
      );
      expect(r.outline.pointsOn(Side.top), [const NormPoint(0.5, 0.1)]);
      expect(r.handle, const SidePointHandle(Side.top, 0));
    });

    test('stops a side point at its neighbour instead of folding back', () {
      final two = PageOutline(
        Corners.inset(0.2),
        top: const [NormPoint(0.4, 0.15), NormPoint(0.6, 0.15)],
      );
      final r = dragHandle(
        two,
        const SidePointHandle(Side.top, 0),
        const NormPoint(0.7, 0.15),
      );
      expect(r.outline, two);
    });
  });

  group('dragHandle on a stranded side', () {
    final three = PageOutline(
      Corners.inset(0.2),
      top: const [
        NormPoint(0.3, 0.15),
        NormPoint(0.5, 0.15),
        NormPoint(0.7, 0.15),
      ],
    );

    test('still moves side points after a corner drag broke their order', () {
      final stranded = dragHandle(
        three,
        const CornerHandle(1),
        const NormPoint(0.4, 0.2),
      ).outline;
      expect(isFlattenable(stranded), isFalse);
      final r = dragHandle(
        stranded,
        const SidePointHandle(Side.top, 2),
        const NormPoint(0.35, 0.12),
      );
      expect(r.outline.pointsOn(Side.top)[2], const NormPoint(0.35, 0.12));
    });

    test('refuses a side point dragged past the opposite side', () {
      final one = PageOutline(
        Corners.inset(0.2),
        top: const [NormPoint(0.5, 0.15)],
      );
      final r = dragHandle(
        one,
        const SidePointHandle(Side.top, 0),
        const NormPoint(0.5, 0.95),
      );
      expect(r.outline, one);
    });

    test('keeps the ghost when its first point would land out of place', () {
      final square = PageOutline(Corners.inset(0.2));
      final r = dragHandle(
        square,
        const GhostHandle(Side.top),
        const NormPoint(0.5, 0.95),
      );
      expect(r.outline, square);
      expect(r.handle, const GhostHandle(Side.top));
    });
  });

  group('isFlattenable', () {
    test('accepts a convex outline with ordered side points', () {
      expect(
        isFlattenable(
          PageOutline(Corners.inset(0.2), top: const [NormPoint(0.5, 0.1)]),
        ),
        isTrue,
      );
    });

    test('rejects crossed corners', () {
      final crossed = PageOutline(
        Corners.inset(0.2),
      ).moveCorner(0, const NormPoint(0.9, 0.9));
      expect(isFlattenable(crossed), isFalse);
    });

    test('rejects side points out of order along their side', () {
      final folded = PageOutline(
        Corners.inset(0.2),
        top: const [NormPoint(0.4, 0.15), NormPoint(0.6, 0.15)],
      ).moveSidePoint(Side.top, 0, const NormPoint(0.7, 0.15));
      expect(isFlattenable(folded), isFalse);
    });
  });

  group('nearestHandle', () {
    const handles = [
      (CornerHandle(0), Offset(100, 100)),
      (GhostHandle(Side.top), Offset(120, 100)),
    ];

    test('picks the closest handle when two are within reach', () {
      expect(
        nearestHandle(handles, const Offset(114, 104)),
        const GhostHandle(Side.top),
      );
      expect(
        nearestHandle(handles, const Offset(104, 96)),
        const CornerHandle(0),
      );
    });

    test('reaches at least 24 px from the handle centre', () {
      expect(
        nearestHandle(handles, const Offset(100, 124)),
        const CornerHandle(0),
      );
      expect(nearestHandle(handles, const Offset(60, 100)), isNull);
    });
  });

  group('sideHit', () {
    final curves = {
      Side.top: const [Offset(0, 0), Offset(100, 0)],
      Side.right: const [Offset(100, 0), Offset(100, 100)],
    };

    test('finds the side under the touch and the closest point on it', () {
      final hit = sideHit(curves, const Offset(40, 10));
      expect(hit?.side, Side.top);
      expect(hit?.at, const Offset(40, 0));
    });

    test('misses a touch far from every side', () {
      expect(sideHit(curves, const Offset(50, 50)), isNull);
    });
  });

  group('loupeCenter', () {
    test('sits in the top corner across from the finger', () {
      const area = Size(300, 400);
      expect(
        loupeCenter(area, const Offset(50, 60), 100),
        const Offset(242, 58),
      );
      expect(
        loupeCenter(area, const Offset(250, 60), 100),
        const Offset(58, 58),
      );
    });
  });
}
