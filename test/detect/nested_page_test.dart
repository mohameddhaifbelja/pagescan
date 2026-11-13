import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:pagescan/core/model/corners.dart';
import 'package:pagescan/core/model/norm_point.dart';
import 'package:pagescan/core/model/page_outline.dart';
import 'package:pagescan/core/page_detector.dart';
import 'package:pagescan/detect/opencv_page_detector.dart';

import 'scenes.dart';

/// Scenes where a brighter shape lies inside a larger outline: a page on a desk, or an object on a page.
const _page = [
  NormPoint(0.2, 0.15),
  NormPoint(0.8, 0.16),
  NormPoint(0.79, 0.85),
  NormPoint(0.21, 0.84),
];

const _desk = [
  NormPoint(0.06, 0.06),
  NormPoint(0.94, 0.06),
  NormPoint(0.96, 0.95),
  NormPoint(0.04, 0.95),
];

late Directory _dir;
var _count = 0;

/// Worst corner miss of the detected outline against [truth], in image fractions.
Future<double> _miss(img.Image image, List<NormPoint> truth) async =>
    _cornerMiss(
      await const OpenCvPageDetector().detect(
        saveJpg(_dir, image, 'nested${_count++}'),
      ),
      truth,
    );

/// As [_miss], with [image] handed over as a live camera frame.
Future<double> _liveMiss(img.Image image, List<NormPoint> truth) async {
  final bytes = Uint8List(image.width * image.height);
  for (final p in image) {
    bytes[p.y * image.width + p.x] = p.r.toInt();
  }
  final frame = LumaFrame(
    bytes: bytes,
    width: image.width,
    height: image.height,
    rowStride: image.width,
  );
  return _cornerMiss(
    await const OpenCvPageDetector().detectFrame(frame),
    truth,
  );
}

double _cornerMiss(PageOutline? outline, List<NormPoint> truth) {
  expect(outline, isNotNull, reason: 'a page should be found');
  final expected = Corners.fromUnordered(truth).asList;
  final found = (outline as PageOutline).corners.asList;
  return [
    for (var i = 0; i < 4; i++)
      sqrt(
        pow(found[i].x - expected[i].x, 2) + pow(found[i].y - expected[i].y, 2),
      ),
  ].reduce(max);
}

/// Paper on 0.1..0.9 of a 1200x1600 frame with a dark band [band] wide, [inset] in from the paper edge, both shares of the width.
({img.Image image, List<NormPoint> paper, List<NormPoint> inner}) _edgeBand(
  double inset, {
  double band = 0.03,
  int grey = 40,
}) {
  const w = 1200, h = 1600;
  List<NormPoint> box(double dx) {
    final dy = dx * w / h;
    return [
      NormPoint(0.1 + dx, 0.1 + dy),
      NormPoint(0.9 - dx, 0.1 + dy),
      NormPoint(0.9 - dx, 0.9 - dy),
      NormPoint(0.1 + dx, 0.9 - dy),
    ];
  }

  final (paper, inner) = (box(0), box(inset + band));
  final image = paint(
    paint(
      scene(paper, width: w, height: h),
      box(inset),
      grey: grey,
    ),
    inner,
  );
  return (image: image, paper: paper, inner: inner);
}

const _paper = [
  NormPoint(0.1, 0.1),
  NormPoint(0.9, 0.1),
  NormPoint(0.9, 0.9),
  NormPoint(0.1, 0.9),
];

/// Paper on 0.1..0.9 of a 1200x1600 frame with a printed band, darkened to 70% where [inShadow].
img.Image _bandInShadow(bool Function(double x, double y) inShadow) {
  var image = scene(_paper, width: 1200, height: 1600);
  image = block(image, 40, x0: 0.14, y0: 0.13, x1: 0.86, y1: 0.87);
  image = block(image, 245, x0: 0.17, y0: 0.1525, x1: 0.83, y1: 0.8475);
  return shade(image, (x, y) => inShadow(x, y) ? 0.7 : 1);
}

img.Image _rect(
  img.Image image,
  int grey,
  double x0,
  double y0,
  double x1,
  double y1,
) => block(image, grey, x0: x0, y0: y0, x1: x1, y1: y1);

void main() {
  setUpAll(() => _dir = Directory.systemTemp.createTempSync('nested'));
  tearDownAll(() => _dir.deleteSync(recursive: true));

  group('finds the page, not a brighter object on it:', () {
    final scenes = {
      'a white table (250) on a grey page (200)': () =>
          _rect(scene(_page, pageGrey: 200), 250, 0.3, 0.3, 0.7, 0.7),
      'a ruled white table on a page of 205': () => _rect(
        _rect(scene(_page, pageGrey: 205), 30, 0.28, 0.4, 0.72, 0.75),
        250,
        0.285,
        0.405,
        0.715,
        0.745,
      ),
      'a yellow sticky note (231) on a shaded page (190)': () =>
          _rect(scene(_page, pageGrey: 190), 231, 0.4, 0.4, 0.75, 0.75),
      'a white receipt (250) on a kraft envelope (150)': () =>
          _rect(scene(_page, pageGrey: 150), 250, 0.3, 0.3, 0.72, 0.72),
      'a white card (250) in a grey shadow (200) on cream paper (225)': () =>
          _rect(
            _rect(scene(_page, pageGrey: 225), 200, 0.26, 0.215, 0.74, 0.785),
            250,
            0.28,
            0.23,
            0.72,
            0.77,
          ),
      'a sunlit patch (250) on a page of 200': () =>
          _rect(scene(_page, pageGrey: 200), 250, 0.5, 0.25, 0.72, 0.75),
    };
    for (final MapEntry(key: name, value: build) in scenes.entries) {
      test(name, () async {
        expect(await _miss(build(), _page), lessThan(0.01));
      });
    }
  });

  group('finds the paper, not the inside of a printed border band:', () {
    for (final grey in [40, 120]) {
      for (final band in [0.015, 0.03, 0.06]) {
        test('grey $grey, $band of the width', () async {
          final image = _rect(scene(_page), grey, 0.24, 0.2, 0.76, 0.8);
          final inset = band * sceneWidth / sceneHeight;
          _rect(image, 245, 0.24 + band, 0.2 + inset, 0.76 - band, 0.8 - inset);
          expect(await _miss(image, _page), lessThan(0.01));
        });
      }
    }
  });

  test(
    'finds the paper when a printed band is in and one paper side is in shadow',
    () async {
      final image = _bandInShadow(
        (x, y) => y > 0.87 && y < 0.9 && x > 0.1 && x < 0.9,
      );
      expect(await _miss(image, _paper), lessThan(0.01));
      expect(await _liveMiss(image, _paper), lessThan(0.01));
    },
  );

  test(
    'finds the paper on both paths when a 0.03 band at its edge differs from the floor',
    () async {
      final band = _edgeBand(0, grey: 120);
      expect(await _miss(band.image, band.paper), lessThan(0.01));
      expect(await _liveMiss(band.image, band.paper), lessThan(0.01));
    },
  );

  test(
    'finds the paper on both paths when a band is 0.02 of the width in from its edge',
    () async {
      final band = _edgeBand(0.02);
      expect(await _miss(band.image, band.paper), lessThan(0.01));
      expect(await _liveMiss(band.image, band.paper), lessThan(0.01));
    },
  );

  test('finds the page, not a sunlit half reaching three of its edges', () async {
    // The lit part covers 28% of the frame. The strip check rejects it, as three page sides run through the unlit part; the 85% and 0.03 band tests pin the margin rule.
    const lit = [
      NormPoint(0.39, 0.1532),
      NormPoint(0.8, 0.16),
      NormPoint(0.79, 0.85),
      NormPoint(0.39, 0.8431),
    ];
    final image = paint(scene(_page, pageGrey: 200), lit, grey: 250);
    expect(await _miss(image, _page), lessThan(0.01));
  });

  group(
    'the nested floor lies between a fifth and a quarter of the frame:',
    () {
      test(
        'a receipt on 20.8% of the frame does not replace the envelope',
        () async {
          final image = _rect(
            scene(_page, pageGrey: 150),
            250,
            0.3,
            0.24,
            0.7,
            0.76,
          );
          expect(await _miss(image, _page), lessThan(0.01));
        },
      );

      test('a page on 23.2% of the frame replaces the desk', () async {
        const small = [
          NormPoint(0.26, 0.26),
          NormPoint(0.74, 0.26),
          NormPoint(0.74, 0.743),
          NormPoint(0.26, 0.743),
        ];
        final image = paint(scene(_desk, pageGrey: 190), small);
        expect(await _miss(image, small), lessThan(0.01));
      });
    },
  );

  group('finds the page, not the desk, with the desk all in frame:', () {
    for (final desk in [190, 205]) {
      test('a page of 245 on a desk of $desk', () async {
        final image = paint(scene(_desk, pageGrey: desk), _page);
        expect(await _miss(image, _page), lessThan(0.01));
      });
    }

    test(
      'a page of 230 on a desk of 190 with a white strip along the desk top',
      () async {
        // A keyboard, another sheet or glare lying just inside the desk outline.
        final desk = block(
          scene(_desk, pageGrey: 190),
          250,
          x0: 0.07,
          y0: 0.064,
          x1: 0.93,
          y1: 0.11,
        );
        final image = paint(desk, _page, grey: 230);
        expect(await _miss(image, _page), lessThan(0.01));
      },
    );
  });

  test(
    'finds the page on a desk with white strips along two desk sides',
    () async {
      const square = [
        NormPoint(0.06, 0.06),
        NormPoint(0.94, 0.06),
        NormPoint(0.94, 0.94),
        NormPoint(0.06, 0.94),
      ];
      var desk = scene(square, pageGrey: 190);
      desk = block(desk, 250, x0: 0.064, y0: 0.064, x1: 0.936, y1: 0.11);
      desk = block(desk, 250, x0: 0.89, y0: 0.064, x1: 0.936, y1: 0.936);
      final image = paint(desk, _page);
      expect(await _miss(image, _page), lessThan(0.01));
    },
  );

  test(
    'finds the page turned 13 degrees with a thin shadow on a desk, on both paths',
    () async {
      // The shadowed rim's outline beats the page unless every page side must be brighter than just outside it.
      List<NormPoint> turned(double shift) {
        final a = 13 * pi / 180;
        NormPoint at(double x, double y) => NormPoint(
          (300 + x * cos(a) - y * sin(a) + shift) / sceneWidth,
          (400 + x * sin(a) + y * cos(a) + shift) / sceneHeight,
        );
        return [at(-150, -195), at(150, -195), at(150, 195), at(-150, 195)];
      }

      const desk = [
        NormPoint(0.05, 0.05),
        NormPoint(0.95, 0.05),
        NormPoint(0.95, 0.95),
        NormPoint(0.05, 0.95),
      ];
      for (final (deskGrey, pageGrey) in [(163, 250), (151, 240), (173, 235)]) {
        final shadow = paint(
          scene(desk, pageGrey: deskGrey),
          turned(8),
          grey: (deskGrey * 0.6).round(),
        );
        final image = paint(shadow, turned(0), grey: pageGrey);
        expect(await _miss(image, turned(0)), lessThan(0.015));
        expect(await _liveMiss(image, turned(0)), lessThan(0.015));
      }
    },
  );

  group('known limits, asserted as they stand:', () {
    for (final sides in [3, 4]) {
      test(
        'a page on a desk with white strips along $sides desk sides gives the desk',
        () async {
          // A white desk mat, or bright objects along the desk edges.
          const square = [
            NormPoint(0.06, 0.06),
            NormPoint(0.94, 0.06),
            NormPoint(0.94, 0.94),
            NormPoint(0.06, 0.94),
          ];
          const strips = [
            (0.064, 0.064, 0.936, 0.11),
            (0.89, 0.064, 0.936, 0.936),
            (0.064, 0.89, 0.936, 0.936),
            (0.064, 0.064, 0.11, 0.936),
          ];
          var desk = scene(square, pageGrey: 190);
          for (final (x0, y0, x1, y1) in strips.take(sides)) {
            desk = block(desk, 250, x0: x0, y0: y0, x1: x1, y1: y1);
          }
          final image = paint(desk, _page);
          expect(await _miss(image, square), lessThan(0.01));
        },
      );
    }

    test(
      'a page cut by a frame edge on a light desk cut by the same edge gives the desk',
      () async {
        const desk = [
          NormPoint(0.05, 0.05),
          NormPoint(0.95, 0.05),
          NormPoint(0.95, 1.2),
          NormPoint(0.05, 1.2),
        ];
        const page = [
          NormPoint(0.2, 0.4),
          NormPoint(0.8, 0.4),
          NormPoint(0.8, 1.1),
          NormPoint(0.2, 1.1),
        ];
        final image = paint(scene(desk, pageGrey: 170), page, grey: 240);
        final clamped = [for (final p in desk) NormPoint(p.x, min(p.y, 1))];
        expect(await _miss(image, clamped), lessThan(0.01));
      },
    );

    test(
      'a band with two paper sides in shadow gives the inside of the band, photo and live frame',
      () async {
        final image = _bandInShadow(
          (x, y) =>
              (y > 0.87 && y < 0.9 && x > 0.1 && x < 0.9) ||
              (x > 0.87 && x < 0.9 && y > 0.1 && y < 0.9),
        );
        const inner = [
          NormPoint(0.17, 0.1525),
          NormPoint(0.83, 0.1525),
          NormPoint(0.83, 0.8475),
          NormPoint(0.17, 0.8475),
        ];
        expect(await _miss(image, inner), lessThan(0.01));
        expect(await _liveMiss(image, inner), lessThan(0.01));
      },
    );

    test(
      'a band 0.06 wide at the paper edge gives the inside of the band, photo and live frame',
      () async {
        final band = _edgeBand(0, band: 0.06, grey: 120);
        expect(await _miss(band.image, band.inner), lessThan(0.01));
        expect(await _liveMiss(band.image, band.inner), lessThan(0.01));
      },
    );

    test(
      'a band 0.015 of the width in: the photo finds the paper, the live frame the inside of the band',
      () async {
        final band = _edgeBand(0.015);
        expect(await _miss(band.image, band.paper), lessThan(0.01));
        expect(await _liveMiss(band.image, band.inner), lessThan(0.01));
      },
    );

    test(
      'a receipt covering 29% of the frame on a kraft envelope is taken for the page',
      () async {
        const receipt = [
          NormPoint(0.25, 0.22),
          NormPoint(0.75, 0.22),
          NormPoint(0.75, 0.8),
          NormPoint(0.25, 0.8),
        ];
        final image = _rect(
          scene(_page, pageGrey: 150),
          250,
          0.25,
          0.22,
          0.75,
          0.8,
        );
        expect(await _miss(image, receipt), lessThan(0.01));
      },
    );

    test(
      'a page only 25 brighter than a desk all in frame gives the desk',
      () async {
        final image = paint(scene(_desk, pageGrey: 220), _page);
        expect(await _miss(image, _desk), lessThan(0.01));
      },
    );

    test('a page darker than a desk all in frame gives the desk', () async {
      final image = paint(scene(_desk, pageGrey: 200), _page, grey: 70);
      expect(await _miss(image, _desk), lessThan(0.01));
    });

    test('a page covering 85% of a desk all in frame gives the desk', () async {
      const large = [
        NormPoint(0.1, 0.1),
        NormPoint(0.9, 0.1),
        NormPoint(0.92, 0.91),
        NormPoint(0.08, 0.91),
      ];
      final image = paint(scene(_desk, pageGrey: 190), large);
      expect(await _miss(image, _desk), lessThan(0.01));
    });

    test(
      'a page on 19% of the frame on a desk all in frame gives the desk',
      () async {
        const small = [
          NormPoint(0.28, 0.28),
          NormPoint(0.72, 0.28),
          NormPoint(0.72, 0.712),
          NormPoint(0.28, 0.712),
        ];
        final image = paint(scene(_desk, pageGrey: 190), small);
        expect(await _miss(image, _desk), lessThan(0.01));
      },
    );
  });
}
