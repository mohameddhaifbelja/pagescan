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

const _tolerance = 0.01;
const _detector = OpenCvPageDetector();

late Directory _dir;
var _count = 0;

const _skewed = [
  NormPoint(0.25, 0.12),
  NormPoint(0.82, 0.2),
  NormPoint(0.74, 0.9),
  NormPoint(0.14, 0.8),
];

const _upright = [
  NormPoint(0.2, 0.15),
  NormPoint(0.8, 0.15),
  NormPoint(0.8, 0.85),
  NormPoint(0.2, 0.85),
];

Future<PageOutline?> _detect(img.Image image) =>
    _detector.detect(saveJpg(_dir, image, 'scene${_count++}'));

double _cornerError(PageOutline outline, List<NormPoint> truth) {
  final expected = Corners.fromUnordered(truth).asList;
  final actual = outline.corners.asList;
  return [
    for (var i = 0; i < 4; i++)
      sqrt(
        pow(actual[i].x - expected[i].x, 2) +
            pow(actual[i].y - expected[i].y, 2),
      ),
  ].reduce(max);
}

Future<PageOutline> _expectPage(img.Image image, List<NormPoint> truth) async {
  final outline = await _detect(image);
  expect(outline, isNotNull, reason: 'a page should be found');
  expect(_cornerError(outline!, truth), lessThan(_tolerance));
  return outline;
}

/// Worst distance, normalised, from the true bowed edge to the detected side curve.
double _sideError(PageOutline outline, Side side, List<NormPoint> truth) {
  final curve = outline.sideCurve(side, samplesPerSpan: 16);
  double gap(NormPoint p) => [
    for (final q in curve) sqrt(pow(p.x - q.x, 2) + pow(p.y - q.y, 2)),
  ].reduce(min);
  return truth.map(gap).reduce(max);
}

void main() {
  setUpAll(() => _dir = Directory.systemTemp.createTempSync('opencv_detect'));
  tearDownAll(() => _dir.deleteSync(recursive: true));

  group('finds the page', () {
    test('on a dark desk', () async {
      final outline = await _expectPage(scene(_skewed), _skewed);
      expect(outline.isStraight, isTrue);
    });

    test('on a light desk', () async {
      await _expectPage(scene(_skewed, background: 190), _skewed);
    });

    test('a light grey page on a white desk', () async {
      await _expectPage(
        scene(_skewed, background: 250, pageGrey: 205),
        _skewed,
      );
    });

    test('on a noisy striped background', () async {
      final random = Random(7);
      final image = scene(_skewed);
      for (final p in image) {
        final onPage = p.r > 200;
        final stripe = (p.x ~/ 12).isEven ? 30 : 0;
        final base = onPage ? 230 : 40 + stripe;
        final v = (base + random.nextInt(40) - 20).clamp(0, 255);
        p.setRgb(v, v, v);
      }
      await _expectPage(image, _skewed);
    });

    test('under a shadow over 40% of the page', () async {
      await _expectPage(
        shade(scene(_upright), (x, y) => x < 0.45 ? 0.85 : 1),
        _upright,
      );
    });

    test('under a left-to-right lighting gradient', () async {
      await _expectPage(
        shade(scene(_upright, pageGrey: 235), (x, y) => 1.08 - 0.4 * x),
        _upright,
      );
    });

    test('rotated 30 degrees', () async {
      final rotated = [
        for (var i = 0; i < 4; i++)
          NormPoint(
            0.5 + 0.3 * cos(pi / 6 + i * pi / 2 + pi / 4) * 4 / 3,
            0.5 + 0.3 * sin(pi / 6 + i * pi / 2 + pi / 4),
          ),
      ];
      await _expectPage(scene(rotated), rotated);
    });

    test('holding lines of dark text', () async {
      final image = scene(_skewed);
      for (var row = 0; row < 14; row++) {
        block(
          image,
          20,
          x0: 0.3,
          y0: 0.25 + row * 0.04,
          x1: 0.65,
          y1: 0.26 + row * 0.04,
        );
      }
      await _expectPage(image, _skewed);
    });

    test('cut off by the bottom of the frame', () async {
      const page = [
        NormPoint(0.25, 0.3),
        NormPoint(0.75, 0.28),
        NormPoint(0.8, 1.2),
        NormPoint(0.2, 1.2),
      ];
      final outline = await _detect(scene(page));
      expect(outline, isNotNull);
      final c = outline!.corners;
      expect(c.topLeft.x, closeTo(0.25, _tolerance));
      expect(c.topRight.y, closeTo(0.28, _tolerance));
      expect(c.bottomLeft.y, closeTo(1, _tolerance));
    });

    test('on a light desk lit brighter than the floor below it', () async {
      // v1 returned the desk here: page 245 on a desk of 190 above a floor of 40.
      const page = [
        NormPoint(0.25, 0.1),
        NormPoint(0.75, 0.12),
        NormPoint(0.72, 0.6),
        NormPoint(0.22, 0.58),
      ];
      final image = block(scene(const []), 190, y1: 0.7);
      await _expectPage(paint(image, page), page);
    });
  });

  group('bends a curled side', () {
    test('a top edge bowing up 4% of the frame', () async {
      final top = bowedSide(_upright[0], _upright[1], 0.04);
      final outline = await _expectPage(
        scene([...top, _upright[2], _upright[3]]),
        _upright,
      );
      expect(outline.pointsOn(Side.top), isNotEmpty);
      expect(_sideError(outline, Side.top, top), lessThan(_tolerance));
      expect(outline.pointsOn(Side.bottom), isEmpty);
    });

    test('a bottom edge with an S-shaped curl', () async {
      final bottom = bowedSide(
        _upright[2],
        _upright[3],
        0.025,
        shape: (t) => sin(2 * pi * t),
      );
      final outline = await _expectPage(
        scene([_upright[0], _upright[1], ...bottom]),
        _upright,
      );
      expect(outline.pointsOn(Side.bottom).length, greaterThanOrEqualTo(2));
      expect(_sideError(outline, Side.bottom, bottom), lessThan(_tolerance));
    });

    test('two sides of a page curling up from the desk', () async {
      final right = bowedSide(_skewed[1], _skewed[2], 0.03);
      final left = bowedSide(_skewed[3], _skewed[0], 0.03);
      final outline = await _expectPage(scene([...right, ...left]), _skewed);
      expect(_sideError(outline, Side.right, right), lessThan(_tolerance));
      expect(_sideError(outline, Side.left, left), lessThan(_tolerance));
      expect(outline.pointsOn(Side.top), isEmpty);
    });
  });

  group('returns null for', () {
    test('a blank image', () async {
      expect(await _detect(scene(const [], background: 128)), isNull);
    });

    test('pure noise', () async {
      final random = Random(3);
      final image = scene(const []);
      for (final p in image) {
        final v = random.nextInt(256);
        p.setRgb(v, v, v);
      }
      expect(await _detect(image), isNull);
    });

    test('a bright wall above a small page on a dark desk', () async {
      const page = [
        NormPoint(0.4, 0.6),
        NormPoint(0.55, 0.6),
        NormPoint(0.55, 0.75),
        NormPoint(0.4, 0.75),
      ];
      final image = block(scene(const []), 235, y1: 0.4);
      expect(await _detect(paint(image, page)), isNull);
    });

    test('a bright block filling a corner of the frame', () async {
      expect(
        await _detect(block(scene(const []), 245, x0: 0.5, y0: 0.3)),
        isNull,
      );
    });

    test('a disc', () async {
      final disc = [
        for (var i = 0; i < 64; i++)
          NormPoint(
            0.5 + 0.35 * cos(i * pi / 32),
            0.5 + 0.26 * sin(i * pi / 32),
          ),
      ];
      expect(await _detect(scene(disc)), isNull);
    });
  });

  test('throws UnreadableImageException for a missing file', () async {
    await expectLater(
      _detector.detect('${_dir.path}/missing.jpg'),
      throwsA(isA<UnreadableImageException>()),
    );
  });

  group('detectFrame', () {
    LumaFrame frame(img.Image image, {int padding = 0}) {
      final stride = image.width + padding;
      final bytes = Uint8List(stride * image.height);
      for (final p in image) {
        bytes[p.y * stride + p.x] = p.r.toInt();
      }
      return LumaFrame(
        bytes: bytes,
        width: image.width,
        height: image.height,
        rowStride: stride,
      );
    }

    test('finds the page in a padded 640x480 frame', () async {
      final image = scene(_skewed, width: 640, height: 480);
      final outline = await _detector.detectFrame(frame(image, padding: 64));
      expect(_cornerError(outline!, _skewed), lessThan(_tolerance));
    });

    test('finds the page in a 1280x720 frame it shrinks first', () async {
      final image = scene(_skewed, width: 1280, height: 720);
      final outline = await _detector.detectFrame(frame(image));
      expect(_cornerError(outline!, _skewed), lessThan(2 * _tolerance));
    });

    test(
      'finds a page a bright bar touches, which only the line search finds, in a padded 960x1280 frame',
      () async {
        const page = [
          NormPoint(0.25, 0.2),
          NormPoint(0.75, 0.2),
          NormPoint(0.75, 0.8),
          NormPoint(0.25, 0.8),
        ];
        final image = block(
          scene(page, width: 960, height: 1280),
          245,
          x0: 0.75,
          y0: 0.45,
          x1: 1,
          y1: 0.55,
        );
        final outline = await _detector.detectFrame(frame(image, padding: 64));
        expect(_cornerError(outline!, page), lessThan(_tolerance));
      },
    );

    test('returns null for an empty frame', () async {
      final image = scene(const [], width: 640, height: 480);
      expect(await _detector.detectFrame(frame(image)), isNull);
    });
  });
}
