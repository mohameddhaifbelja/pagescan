import 'dart:io';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:pagescan/core/model/corners.dart';
import 'package:pagescan/core/model/norm_point.dart';
import 'package:pagescan/core/model/page_outline.dart';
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
Future<double> _miss(img.Image image, List<NormPoint> truth) async {
  final outline = await const OpenCvPageDetector().detect(
    saveJpg(_dir, image, 'nested${_count++}'),
  );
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

  test('finds the page, not a sunlit half reaching three of its edges', () async {
    // The lit part covers 28% of the frame; only the margin rule keeps the page.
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

  group('known limits, asserted as they stand:', () {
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
