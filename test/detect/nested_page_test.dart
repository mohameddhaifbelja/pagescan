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

  group('finds the page, not the desk, with the desk all in frame:', () {
    for (final desk in [190, 205]) {
      test('a page of 245 on a desk of $desk', () async {
        final image = paint(scene(_desk, pageGrey: desk), _page);
        expect(await _miss(image, _page), lessThan(0.01));
      });
    }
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
  });
}
