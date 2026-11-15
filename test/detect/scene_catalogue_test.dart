import 'dart:io';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:pagescan/core/model/corners.dart';
import 'package:pagescan/core/model/norm_point.dart';
import 'package:pagescan/core/model/page_outline.dart';
import 'package:pagescan/detect/opencv_page_detector.dart';

import 'scenes.dart';

/// The v1 detector's synthetic scenes, run against the v2 detector.
const _tolerance = 0.01;

late Directory _dir;
var _count = 0;

const _paper = [
  NormPoint(0.12, 0.1),
  NormPoint(0.88, 0.1),
  NormPoint(0.88, 0.9),
  NormPoint(0.12, 0.9),
];

Future<PageOutline?> _detect(img.Image image) => const OpenCvPageDetector()
    .detect(saveJpg(_dir, image, 'catalogue${_count++}'));

Future<void> _expectPage(img.Image image, List<NormPoint> truth) async {
  final outline = await _detect(image);
  expect(outline, isNotNull, reason: 'a page should be found');
  final expected = Corners.fromUnordered(truth).asList;
  for (var i = 0; i < 4; i++) {
    final p = outline!.corners.asList[i];
    expect(
      sqrt(pow(p.x - expected[i].x, 2) + pow(p.y - expected[i].y, 2)),
      lessThan(_tolerance),
    );
  }
}

/// A regular polygon centred in the frame, [radius] in pixels.
List<NormPoint> _regular(int sides, double radius, {double phase = 0}) => [
  for (var i = 0; i < sides; i++)
    NormPoint(
      0.5 + radius / sceneWidth * cos(phase + 2 * pi * i / sides),
      0.5 + radius / sceneHeight * sin(phase + 2 * pi * i / sides),
    ),
];

/// [_paper] with a 3 px dark box from [top] down, a dark [header] band in it, and [rows] dark text rows.
img.Image _boxed({required double top, int rows = 0, double header = 0}) {
  final image = block(scene(_paper), 30, x0: 0.17, y0: top, x1: 0.83, y1: 0.86);
  block(image, 245, x0: 0.175, y0: top + 0.004, x1: 0.825, y1: 0.856);
  block(image, 30, x0: 0.17, y0: top, x1: 0.83, y1: top + header);
  for (var row = 0; row < rows; row++) {
    final y = 0.16 + row * 0.022;
    block(image, 40, x0: 0.2, y0: y, x1: 0.8, y1: y + 0.01);
  }
  return image;
}

void main() {
  setUpAll(() => _dir = Directory.systemTemp.createTempSync('catalogue'));
  tearDownAll(() => _dir.deleteSync(recursive: true));

  group('finds the paper edge, not a box printed on it', () {
    test('a box 5% inside the paper', () async {
      await _expectPage(_boxed(top: 0.14), _paper);
    });

    test('a box 5% inside the paper, full of text', () async {
      await _expectPage(_boxed(top: 0.14, rows: 30), _paper);
    });

    test('a bordered table over the lower half, text above it', () async {
      await _expectPage(_boxed(top: 0.4, rows: 10), _paper);
    });

    test('a box with a dark header band', () async {
      await _expectPage(_boxed(top: 0.14, header: 0.15), _paper);
    });
  });

  test('finds a ruled page whose lines run from edge to edge', () async {
    final image = scene(_paper);
    for (final p in image) {
      if (p.r > 200 && p.y % 24 < 2) p.setRgb(30, 30, 30);
    }
    await _expectPage(image, _paper);
  });

  test('finds a page holding a large dark picture', () async {
    final image = block(
      scene(_paper),
      15,
      x0: 0.3,
      y0: 0.3,
      x1: 0.65,
      y1: 0.65,
    );
    await _expectPage(image, _paper);
  });

  test('finds an open book with one brighter page', () async {
    const spread = [
      NormPoint(0.05, 0.2),
      NormPoint(0.95, 0.2),
      NormPoint(0.95, 0.8),
      NormPoint(0.05, 0.8),
    ];
    final image = block(
      scene(spread, pageGrey: 225),
      250,
      x0: 0.05,
      y0: 0.2,
      x1: 0.5,
      y1: 0.8,
    );
    await _expectPage(image, spread);
  });

  test('finds a page filling all but a thin rim of the frame', () async {
    const filling = [
      NormPoint(0.008, 0.008),
      NormPoint(0.992, 0.008),
      NormPoint(0.992, 0.992),
      NormPoint(0.008, 0.992),
    ];
    await _expectPage(scene(filling), filling);
  });

  test(
    'closes a small folded corner along the two sides that meet there',
    () async {
      // Real photos: a dog-eared or hand-covered corner still marks a page; the best plausible quad beats no outline.
      const folded = [
        NormPoint(0.25, 0.2),
        NormPoint(0.65, 0.21),
        NormPoint(0.75, 0.3),
        NormPoint(0.73, 0.75),
        NormPoint(0.27, 0.73),
      ];
      await _expectPage(scene(folded), const [
        NormPoint(0.25, 0.2),
        NormPoint(0.754, 0.213),
        NormPoint(0.73, 0.75),
        NormPoint(0.27, 0.73),
      ]);
    },
  );

  test(
    'finds the page, not the desk, on a light desk inside the frame',
    () async {
      // v1 returned the desk: page 245 on a desk of 190, the desk all in frame on a floor of 40.
      const desk = [
        NormPoint(0.08, 0.1),
        NormPoint(0.92, 0.1),
        NormPoint(0.97, 0.95),
        NormPoint(0.03, 0.95),
      ];
      const page = [
        NormPoint(0.25, 0.2),
        NormPoint(0.75, 0.22),
        NormPoint(0.73, 0.75),
        NormPoint(0.27, 0.73),
      ];
      await _expectPage(paint(scene(desk, pageGrey: 190), page), page);
    },
  );

  test(
    'known limit: coarse blotchy noise gives an outline along its block edges',
    () async {
      // Its 50 px blocks hold long straight high-contrast edges, as a page does; asserted as it stands.
      final random = Random(5);
      final image = scene(const []);
      for (var y = 0; y < sceneHeight; y += 50) {
        for (var x = 0; x < sceneWidth; x += 50) {
          final v = random.nextBool() ? 230 : 30;
          img.fillRect(
            image,
            x1: x,
            y1: y,
            x2: x + 49,
            y2: y + 49,
            color: img.ColorRgb8(v, v, v),
          );
        }
      }
      expect(await _detect(image), isNotNull);
    },
  );

  test(
    'known limit: a C-shaped region gives an outline of part of it',
    () async {
      // The line search closes a quad on the notch edges; asserted as it stands.
      const square = [
        NormPoint(0.2, 0.15),
        NormPoint(0.8, 0.15),
        NormPoint(0.8, 0.85),
        NormPoint(0.2, 0.85),
      ];
      final image = block(
        scene(square),
        40,
        x0: 0.5,
        y0: 0.35,
        x1: 0.8,
        y1: 0.65,
      );
      expect(await _detect(image), isNotNull);
    },
  );

  group('returns null for', () {
    test('an L-shaped region', () async {
      const lShape = [
        NormPoint(0.1, 0.1),
        NormPoint(0.5, 0.1),
        NormPoint(0.5, 0.5),
        NormPoint(0.9, 0.5),
        NormPoint(0.9, 0.9),
        NormPoint(0.1, 0.9),
      ];
      expect(await _detect(scene(lShape)), isNull);
    });

    test('a regular hexagon', () async {
      expect(await _detect(scene(_regular(6, 230))), isNull);
    });

    test('a regular octagon', () async {
      expect(await _detect(scene(_regular(8, 270, phase: pi / 8))), isNull);
    });

    test('a triangle', () async {
      const triangle = [
        NormPoint(0.1, 0.9),
        NormPoint(0.5, 0.05),
        NormPoint(0.9, 0.9),
      ];
      expect(await _detect(scene(triangle)), isNull);
    });

    test('a page covering under a tenth of the frame', () async {
      const small = [
        NormPoint(0.4, 0.4),
        NormPoint(0.6, 0.4),
        NormPoint(0.6, 0.6),
        NormPoint(0.4, 0.6),
      ];
      expect(await _detect(scene(small)), isNull);
    });
  });
}
