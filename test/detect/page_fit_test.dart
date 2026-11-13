import 'dart:math';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:pagescan/core/model/norm_point.dart';
import 'package:pagescan/core/model/page_outline.dart';
import 'package:pagescan/detect/page_fit.dart';
import 'package:pagescan/detect/polygon.dart';

const _w = 400;
const _h = 500;

const _skewed = [Pt(90, 60), Pt(330, 85), Pt(310, 440), Pt(70, 410)];

/// Dense points along the closed polygon through [vertices].
List<Pt> _trace(List<Pt> vertices, {bool closed = true}) => [
  for (var i = 0; i < vertices.length - (closed ? 0 : 1); i++)
    for (var t = 0.0; t < 1; t += 0.005)
      vertices[i] + (vertices[(i + 1) % vertices.length] - vertices[i]) * t,
];

EdgeMap _edges(Iterable<Pt> lit) {
  final pixels = Uint8List(_w * _h);
  for (final p in lit) {
    final (x, y) = (p.x.round(), p.y.round());
    if (x >= 0 && x < _w && y >= 0 && y < _h) pixels[y * _w + x] = 255;
  }
  return EdgeMap(pixels, _w, _h);
}

/// A grey image of [ground], lit to [shade] inside each convex clockwise polygon in turn.
Uint8List _gray(int ground, Map<List<Pt>, int> shades) {
  final pixels = Uint8List(_w * _h)..fillRange(0, _w * _h, ground);
  for (final MapEntry(key: quad, value: shade) in shades.entries) {
    for (var y = 0; y < _h; y++) {
      for (var x = 0; x < _w; x++) {
        final p = Pt(x.toDouble(), y.toDouble());
        final inside = [
          for (var i = 0; i < quad.length; i++)
            (quad[(i + 1) % quad.length] - quad[i]).x * (p - quad[i]).y -
                (quad[(i + 1) % quad.length] - quad[i]).y * (p - quad[i]).x,
        ].every((cross) => cross >= 0);
        if (inside) pixels[y * _w + x] = shade;
      }
    }
  }
  return pixels;
}

double _worstCornerError(PageFit fit, List<Pt> truth) => [
  for (var i = 0; i < 4; i++) fit.corners[i].distanceTo(truth[i]),
].reduce(max);

void main() {
  test('fits a skewed page whose outline the edges trace', () {
    final fit = fitPage(_trace(_skewed), _edges(_trace(_skewed)))!;
    expect(_worstCornerError(fit, _skewed), lessThan(1));
    expect(fit.sides, everyElement(isEmpty));
    expect(fit.score, greaterThan(0.3));
  });

  test('starts the corners at the top-left whatever the boundary order', () {
    final boundary = _trace(_skewed.reversed.toList());
    final fit = fitPage(boundary, _edges(boundary))!;
    expect(_worstCornerError(fit, _skewed), lessThan(1));
  });

  test('rejects an outline no edge supports', () {
    expect(fitPage(_trace(_skewed), _edges(const [])), isNull);
  });

  test('rejects an outline lost in edge clutter', () {
    final random = Random(7);
    final clutter = [
      for (var i = 0; i < _w * _h * 0.4; i++)
        Pt(random.nextDouble() * _w, random.nextDouble() * _h),
    ];
    final edges = _edges([..._trace(_skewed), ...clutter]);
    expect(fitPage(_trace(_skewed), edges), isNull);
  });

  test('rejects an outline with one unsupported side', () {
    final edges = _edges(_trace(_skewed.sublist(0, 3), closed: false));
    expect(fitPage(_trace(_skewed), edges), isNull);
  });

  test('rejects a page covering under a tenth of the image', () {
    const small = [Pt(100, 100), Pt(180, 100), Pt(180, 200), Pt(100, 200)];
    expect(fitPage(_trace(small), _edges(_trace(small))), isNull);
  });

  group('at the limits that stop wrong pages', () {
    bool fits(List<Pt> quad) =>
        fitPage(_trace(quad), _edges(_trace(quad))) != null;

    test('a page just over a tenth of the image fits, just under does not', () {
      expect(
        fits(const [Pt(100, 100), Pt(240, 100), Pt(240, 246), Pt(100, 246)]),
        isTrue,
      );
      expect(
        fits(const [Pt(100, 100), Pt(236, 100), Pt(236, 245), Pt(100, 245)]),
        isFalse,
      );
    });

    test('a 42 degree corner fits, a 38 degree one does not', () {
      // Kites with the tip at the top; the other corners stay under 116 degrees.
      List<Pt> kite(double halfTipDeg) {
        final drop = 130 / tan(halfTipDeg * pi / 180);
        return [
          Pt(200, 20),
          Pt(330, 20 + drop),
          Pt(200, 480),
          Pt(70, 20 + drop),
        ];
      }

      expect(cornerAnglesDeg(kite(21)).reduce(max), lessThan(116));
      expect(fits(kite(21)), isTrue);
      expect(fits(kite(19)), isFalse);
    });

    test('a 138 degree corner fits, a 142 degree one does not', () {
      List<Pt> notched(double x) => [
        Pt(60, 60),
        Pt(340, 60),
        Pt(340, 440),
        Pt(x, 300),
      ];
      expect(cornerAnglesDeg(notched(124)).reduce(min), greaterThan(55));
      expect(fits(notched(124)), isTrue);
      expect(fits(notched(136)), isFalse);
    });

    test('a side with edges along 62% of it fits, 44% does not', () {
      const page = [Pt(80, 80), Pt(320, 80), Pt(320, 420), Pt(80, 420)];
      PageFit? withTopLit(double share) => fitPage(
        _trace(page),
        _edges([
          ..._trace(page.sublist(1), closed: false),
          ..._trace([page.last, page.first], closed: false),
          for (var x = 80.0; x <= 80 + 240 * share; x += 1) Pt(x, 80),
        ]),
      );
      expect(withTopLit(0.6), isNotNull);
      expect(withTopLit(0.45), isNull);
    });
  });

  test('rejects a round outline', () {
    final circle = [
      for (var i = 0; i < 360; i++)
        Pt(200 + 150 * cos(i * pi / 180), 250 + 150 * sin(i * pi / 180)),
    ];
    expect(fitPage(circle, _edges(circle)), isNull);
  });

  test('rejects a sliver-cornered outline', () {
    const kite = [Pt(20, 240), Pt(380, 60), Pt(390, 250), Pt(380, 440)];
    expect(fitPage(_trace(kite), _edges(_trace(kite))), isNull);
  });

  test('accepts a page cut off by one frame edge', () {
    const cut = [Pt(80, 120), Pt(320, 110), Pt(330, 499), Pt(70, 499)];
    final visible = _trace([cut[3], cut[0], cut[1], cut[2]], closed: false);
    final fit = fitPage(_trace(cut), _edges(visible))!;
    expect(_worstCornerError(fit, cut), lessThan(1));
  });

  test('rejects a region filling a frame corner', () {
    const block = [Pt(200, 200), Pt(399, 200), Pt(399, 499), Pt(200, 499)];
    final fit = fitPage(_trace(block), _edges(_trace(block)));
    expect(fit, isNull);
  });

  test('bends a curled top side and keeps the others straight', () {
    final curled = [
      for (var t = 0.0; t <= 1; t += 0.002)
        Pt(90 + 240 * t, 60 - 18 * sin(pi * t)),
      ..._trace(const [Pt(330, 60), Pt(330, 440), Pt(90, 440), Pt(90, 60)]),
    ];
    final fit = fitPage(curled, _edges(curled))!;
    expect(fit.sides[Side.top.index], hasLength(1));
    expect(fit.sides[Side.top.index].single.y, closeTo(42, 2));
    for (final side in [Side.right, Side.bottom, Side.left]) {
      expect(fit.sides[side.index], isEmpty);
    }
  });

  group('bestPageFit', () {
    const inner = [Pt(110, 95), Pt(305, 110), Pt(290, 385), Pt(95, 365)];
    final edges = _edges([..._trace(_skewed), ..._trace(inner)]);
    final boundaries = [_trace(inner), _trace(_skewed)];

    test('prefers the larger outline when both are as bright', () {
      final gray = _gray(40, {_skewed: 245});
      final fit = bestPageFit(boundaries, edges, gray)!;
      expect(_worstCornerError(fit, _skewed), lessThan(1));
    });

    test('prefers a clearly brighter page lying on the larger outline', () {
      final gray = _gray(40, {_skewed: 190, inner: 245});
      final fit = bestPageFit(boundaries, edges, gray)!;
      expect(_worstCornerError(fit, inner), lessThan(1));
    });

    test('keeps the larger outline when the inner one is barely brighter', () {
      final gray = _gray(40, {_skewed: 220, inner: 245});
      final fit = bestPageFit(boundaries, edges, gray)!;
      expect(_worstCornerError(fit, _skewed), lessThan(1));
    });

    test(
      'keeps the larger outline when the brighter one is small in the frame',
      () {
        const note = [Pt(130, 150), Pt(280, 160), Pt(270, 330), Pt(125, 320)];
        final gray = _gray(40, {_skewed: 190, note: 245});
        final fit = bestPageFit(
          [_trace(note), _trace(_skewed)],
          _edges([..._trace(_skewed), ..._trace(note)]),
          gray,
        )!;
        expect(_worstCornerError(fit, _skewed), lessThan(1));
      },
    );

    test('keeps the larger outline when the brighter one lies beside it', () {
      const left = [Pt(20, 60), Pt(230, 60), Pt(230, 450), Pt(20, 450)];
      const right = [Pt(250, 60), Pt(390, 60), Pt(390, 450), Pt(250, 450)];
      final gray = _gray(40, {left: 190, right: 245});
      final fit = bestPageFit(
        [_trace(right), _trace(left)],
        _edges([..._trace(left), ..._trace(right)]),
        gray,
      )!;
      expect(_worstCornerError(fit, left), lessThan(1));
    });
  });

  test('normalises the outline to the working image', () {
    final fit = fitPage(_trace(_skewed), _edges(_trace(_skewed)))!;
    final outline = fit.toOutline(_w, _h);
    expect(outline.corners.topLeft.x, closeTo(90 / _w, 0.003));
    expect(outline.corners.bottomLeft.y, closeTo(410 / _h, 0.003));
    expect(outline.isValid, isTrue);
    expect(outline.corners.asList, everyElement(isA<NormPoint>()));
  });

  test('keeps a corner the frame cut off inside the outline', () {
    // The top-right corner lies past the right edge, the bottom ones past the bottom.
    const page = [
      Pt(124.9, 115.9),
      Pt(404.1, 195.3),
      Pt(307.8, 658.8),
      Pt(28.1, 581.8),
    ];
    final visible = _trace(
      page,
    ).where((p) => p.x >= 0 && p.x < _w && p.y >= 0 && p.y < _h).toList();
    final fit = fitPage(visible, _edges(visible))!;
    expect(fit.toOutline(_w, _h).isValid, isTrue);
    expect(fit.corners[1].x, lessThanOrEqualTo(_w - 1));
  });

  test('never returns an outline the model rejects for random cut pages', () {
    final random = Random(99);
    var fits = 0;
    for (var trial = 0; trial < 300; trial++) {
      final page = _cutPage(random);
      final visible = _trace(
        page,
      ).where((p) => p.x >= 0 && p.x < _w && p.y >= 0 && p.y < _h).toList();
      final fit = fitPage(visible, _edges(visible));
      if (fit == null) continue;
      fits++;
      expect(fit.toOutline(_w, _h).isValid, isTrue, reason: '$page');
    }
    expect(fits, greaterThan(100));
  });
}

/// A random tilted page whose bottom side lies past the bottom of the frame.
List<Pt> _cutPage(Random random) {
  double jitter(double span) => (random.nextDouble() - 0.5) * span;
  final angle = jitter(0.6);
  final (hw, hh) = (120 + jitter(60), 180 + jitter(60));
  final centre = Pt(_w / 2 + jitter(40), _h / 2 + 60 + jitter(40));
  return [
    for (final (x, y) in [(-1, -1), (1, -1), (1, 1), (-1, 1)])
      centre +
          Pt(
            hw * x * cos(angle) - hh * y * sin(angle),
            hw * x * sin(angle) + hh * y * cos(angle),
          ) +
          Pt(jitter(12), y > 0 ? 120 : jitter(12)),
  ];
}
