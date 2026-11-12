import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:pagescan/core/model/corners.dart';
import 'package:pagescan/core/model/norm_point.dart';
import 'package:pagescan/imaging/corner_detector_impl.dart';

const _w = 600;
const _h = 800;
const _tolerance = 0.01;

late Directory _dir;
var _fileCount = 0;

/// Paints a page polygon (normalized corners) over a background and returns the image.
img.Image _scene(
  List<NormPoint> page, {
  int background = 40,
  int pageGrey = 245,
  int width = _w,
  int height = _h,
}) {
  final image = img.Image(width: width, height: height);
  img.fill(image, color: img.ColorRgb8(background, background, background));
  return _paint(image, page, grey: pageGrey);
}

/// Paints a polygon given in normalized corners over [image].
img.Image _paint(img.Image image, List<NormPoint> polygon, {int grey = 245}) {
  if (polygon.isEmpty) return image;
  return img.fillPolygon(
    image,
    vertices: [
      for (final p in polygon) img.Point(p.x * image.width, p.y * image.height),
    ],
    color: img.ColorRgb8(grey, grey, grey),
  );
}

/// Paints a grey rectangle given in normalized coordinates, for scenery such as a wall or desk.
img.Image _block(
  img.Image image,
  int grey, {
  double x0 = 0,
  double y0 = 0,
  double x1 = 1,
  double y1 = 1,
}) => img.fillRect(
  image,
  x1: (x0 * image.width).round(),
  y1: (y0 * image.height).round(),
  x2: (x1 * image.width).round() - 1,
  y2: (y1 * image.height).round() - 1,
  color: img.ColorRgb8(grey, grey, grey),
);

/// Scales every pixel by [factor] at its normalized position, for shadows and lighting falloff.
img.Image _shade(img.Image image, double Function(double x, double y) factor) {
  for (final p in image) {
    final v = (p.r * factor(p.x / image.width, p.y / image.height))
        .round()
        .clamp(0, 255);
    p.setRgb(v, v, v);
  }
  return image;
}

String _save(img.Image image) {
  final file = File('${_dir.path}/scene${_fileCount++}.jpg')
    ..writeAsBytesSync(img.encodeJpg(image, quality: 92));
  return file.path;
}

/// A regular polygon centred in the frame, [radius] in pixels.
List<NormPoint> _regularPolygon(int sides, double radius, {double phase = 0}) =>
    [
      for (var i = 0; i < sides; i++)
        NormPoint(
          0.5 + radius / _w * math.cos(phase + 2 * math.pi * i / sides),
          0.5 + radius / _h * math.sin(phase + 2 * math.pi * i / sides),
        ),
    ];

String _saveBytes(Uint8List bytes) {
  final file = File('${_dir.path}/damaged${_fileCount++}.jpg')
    ..writeAsBytesSync(bytes);
  return file.path;
}

/// A small JPEG with the byte at [offset] past its first Huffman table marker set to [value].
Uint8List _damagedHuffmanTable({required int offset, required int value}) {
  final bytes = img.encodeJpg(_scene(_skewed, width: 64, height: 64));
  for (var i = 0; i < bytes.length - 1; i++) {
    if (bytes[i] == 0xFF && bytes[i + 1] == 0xC4) {
      return bytes..[i + offset] = value;
    }
  }
  throw StateError('no Huffman table marker');
}

double _maxCornerError(Corners actual, List<NormPoint> truth) {
  final expected = Corners.fromUnordered(truth).asList;
  var worst = 0.0;
  for (var i = 0; i < 4; i++) {
    final a = actual.asList[i];
    final e = expected[i];
    worst = math.max(
      worst,
      math.sqrt(math.pow(a.x - e.x, 2) + math.pow(a.y - e.y, 2)),
    );
  }
  return worst;
}

Future<void> _expectCorners(img.Image image, List<NormPoint> truth) async {
  final corners = await const ImageCornerDetector().detect(_save(image));
  expect(corners, isNotNull, reason: 'a page should be found');
  expect(_maxCornerError(corners!, truth), lessThan(_tolerance));
}

Future<Corners?> _detect(img.Image image) =>
    const ImageCornerDetector().detect(_save(image));

/// [_axisAligned] with its top and right sides bowed outward by [bow] pixels at their midpoints.
List<NormPoint> _bowed(double bow) => [
  for (var k = 0; k <= 40; k++)
    NormPoint(0.2 + 0.6 * k / 40, 0.15 - bow / _h * math.sin(math.pi * k / 40)),
  for (var k = 0; k <= 40; k++)
    NormPoint(0.8 + bow / _w * math.sin(math.pi * k / 40), 0.15 + 0.7 * k / 40),
  const NormPoint(0.2, 0.85),
];

const _axisAligned = [
  NormPoint(0.2, 0.15),
  NormPoint(0.8, 0.15),
  NormPoint(0.8, 0.85),
  NormPoint(0.2, 0.85),
];

const _smallPage = [
  NormPoint(0.3, 0.5),
  NormPoint(0.7, 0.52),
  NormPoint(0.68, 0.93),
  NormPoint(0.28, 0.9),
];

const _large = [
  NormPoint(0.12, 0.1),
  NormPoint(0.88, 0.11),
  NormPoint(0.87, 0.9),
  NormPoint(0.13, 0.89),
];

const _skewed = [
  NormPoint(0.25, 0.12),
  NormPoint(0.82, 0.2),
  NormPoint(0.74, 0.9),
  NormPoint(0.14, 0.8),
];

void main() {
  setUpAll(() => _dir = Directory.systemTemp.createTempSync('corner_detector'));
  tearDownAll(() => _dir.deleteSync(recursive: true));

  test('finds an axis-aligned white page on a dark background', () async {
    await _expectCorners(_scene(_axisAligned), _axisAligned);
  });

  test('finds a rotated page under perspective skew', () async {
    await _expectCorners(_scene(_skewed), _skewed);
  });

  test('ignores text-like dark marks inside the page', () async {
    final image = _scene(_skewed);
    for (var row = 0; row < 14; row++) {
      final y = (0.25 + row * 0.04) * _h;
      img.fillRect(
        image,
        x1: (0.3 * _w).round(),
        y1: y.round(),
        x2: (0.65 * _w).round(),
        y2: (y + 8).round(),
        color: img.ColorRgb8(20, 20, 20),
      );
    }
    await _expectCorners(image, _skewed);
  });

  test('finds a page holding a large dark picture', () async {
    final image = img.fillRect(
      _scene(_skewed),
      x1: (0.3 * _w).round(),
      y1: (0.3 * _h).round(),
      x2: (0.65 * _w).round(),
      y2: (0.65 * _h).round(),
      color: img.ColorRgb8(15, 15, 15),
    );
    await _expectCorners(image, _skewed);
  });

  test('finds a plain page in a 1500x2000 photo', () async {
    await _expectCorners(_scene(_skewed, width: 1500, height: 2000), _skewed);
  });

  test('finds a ruled page whose lines run from edge to edge', () async {
    final image = _scene(_skewed);
    for (final p in image) {
      if (p.r > 200 && p.y % 24 < 2) p.setRgb(30, 30, 30);
    }
    await _expectCorners(image, _skewed);
  });

  test('finds the page on a noisy textured background', () async {
    final random = math.Random(7);
    final image = _scene(_skewed);
    for (final p in image) {
      final onPage = p.r > 200;
      final stripe = (p.x ~/ 12).isEven ? 30 : 0;
      final base = onPage ? 230 : 40 + stripe;
      final v = (base + random.nextInt(40) - 20).clamp(0, 255);
      p.setRgb(v, v, v);
    }
    await _expectCorners(image, _skewed);
  });

  test('returns the visible part of a page cut off by the frame', () async {
    const visible = [
      NormPoint(0.3, 0.2),
      NormPoint(1, 0.2),
      NormPoint(1, 0.85),
      NormPoint(0.35, 0.85),
    ];
    const page = [
      NormPoint(0.3, 0.2),
      NormPoint(1.3, 0.2),
      NormPoint(1.3, 0.85),
      NormPoint(0.35, 0.85),
    ];
    await _expectCorners(_scene(page), visible);
  });

  test(
    'returns the desk outline for a white page on a lighter desk over a dark floor, a known limit',
    () async {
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
      await _expectCorners(_paint(_scene(desk, pageGrey: 190), page), desk);
    },
  );

  group('returns the paper edge, not a bold box printed on the page', () {
    const paper = [
      NormPoint(0.12, 0.1),
      NormPoint(0.88, 0.1),
      NormPoint(0.88, 0.9),
      NormPoint(0.12, 0.9),
    ];

    /// The paper with a 3 px (about 1.4 mm on A4) dark box line, a dark [header] band of that height inside the box, and [rows] dark text rows [gap] apart from the top.
    img.Image boxed({
      required double top,
      required int rows,
      double gap = 0.022,
      double header = 0,
    }) {
      const line = 3;
      final image = _block(
        _scene(paper),
        30,
        x0: 0.17,
        y0: top,
        x1: 0.83,
        y1: 0.86,
      );
      _block(
        image,
        245,
        x0: 0.17 + line / _w,
        y0: top + line / _h,
        x1: 0.83 - line / _w,
        y1: 0.86 - line / _h,
      );
      _block(image, 30, x0: 0.17, y0: top, x1: 0.83, y1: top + header);
      for (var row = 0; row < rows; row++) {
        final y = 0.16 + row * gap;
        _block(image, 40, x0: 0.2, y0: y, x1: 0.8, y1: y + 0.01);
      }
      return image;
    }

    test('a box 5% inside the paper', () async {
      await _expectCorners(boxed(top: 0.14, rows: 0), paper);
    });

    test('a box 5% inside the paper, full of text', () async {
      await _expectCorners(boxed(top: 0.14, rows: 30), paper);
    });

    test('a bordered table over the lower half, text above it', () async {
      await _expectCorners(boxed(top: 0.4, rows: 10), paper);
    });

    test('a bordered table over the lower half, dense text above it', () async {
      await _expectCorners(boxed(top: 0.4, rows: 17, gap: 0.014), paper);
    });

    test('a box with a dark header band', () async {
      await _expectCorners(boxed(top: 0.14, rows: 0, header: 0.15), paper);
    });
  });

  group('returns the whole page when lighting splits it', () {
    test('a shadow over 40% of the page at 0.85 brightness', () async {
      await _expectCorners(
        _shade(_scene(_large), (x, y) => x < 0.45 ? 0.85 : 1),
        _large,
      );
    });

    test('a left-to-right lighting gradient', () async {
      await _expectCorners(
        _shade(_scene(_large, pageGrey: 235), (x, y) => 1.08 - 0.4 * x),
        _large,
      );
    });

    test('an open book with one brighter page', () async {
      const spread = [
        NormPoint(0.05, 0.2),
        NormPoint(0.95, 0.2),
        NormPoint(0.95, 0.8),
        NormPoint(0.05, 0.8),
      ];
      final image = _block(
        _scene(spread, pageGrey: 225),
        250,
        x0: 0.05,
        y0: 0.2,
        x1: 0.5,
        y1: 0.8,
      );
      await _expectCorners(image, spread);
    });
  });

  group('returns null for scenery cut off by the frame', () {
    test('a bright wall above a small page on a dark desk', () async {
      final image = _block(_scene(const []), 235, y1: 0.4);
      expect(await _detect(_paint(image, _smallPage)), isNull);
    });

    test('a light desk under the page filling the top of the frame', () async {
      const page = [
        NormPoint(0.25, 0.1),
        NormPoint(0.75, 0.12),
        NormPoint(0.72, 0.6),
        NormPoint(0.22, 0.58),
      ];
      final image = _block(_scene(const []), 190, y1: 0.7);
      expect(await _detect(_paint(image, page)), isNull);
    });

    test('a bright block in the bottom-right of the frame', () async {
      final image = _block(_scene(const []), 245, x0: 0.5, y0: 0.3);
      expect(await _detect(image), isNull);
    });

    test('the dark background below a bright strip', () async {
      expect(await _detect(_block(_scene(const []), 235, y1: 0.12)), isNull);
    });

    test(
      'the dark background around a small page under a bright strip',
      () async {
        const page = [
          NormPoint(0.35, 0.4),
          NormPoint(0.65, 0.4),
          NormPoint(0.65, 0.7),
          NormPoint(0.35, 0.7),
        ];
        final image = _block(_scene(const []), 235, y1: 0.12);
        expect(await _detect(_paint(image, page)), isNull);
      },
    );
  });

  test(
    'keeps corners inside the image for a page cut off at a frame corner',
    () async {
      const page = [
        NormPoint(0.3, 0.2),
        NormPoint(1.05, 0.25),
        NormPoint(1.05, 1.05),
        NormPoint(0.25, 0.9),
      ];
      final corners = await _detect(_scene(page));
      expect(corners, isNotNull);
      for (final p in corners!.asList) {
        expect([p.x, p.y], everyElement(inInclusiveRange(0, 1)));
      }
    },
  );

  test('finds a page filling all but a thin rim of the frame', () async {
    const filling = [
      NormPoint(0.008, 0.008),
      NormPoint(0.992, 0.008),
      NormPoint(0.992, 0.992),
      NormPoint(0.008, 0.992),
    ];
    await _expectCorners(_scene(filling), filling);
  });

  test('returns null for a blank image', () async {
    expect(await _detect(_scene(const [], background: 128)), isNull);
  });

  test('returns null for pure noise', () async {
    final random = math.Random(3);
    final image = img.Image(width: _w, height: _h);
    for (final p in image) {
      final v = random.nextInt(256);
      p.setRgb(v, v, v);
    }
    expect(await _detect(image), isNull);
  });

  test('returns null for coarse blotchy noise with strong contrast', () async {
    final random = math.Random(5);
    final image = img.Image(width: _w, height: _h);
    for (var y = 0; y < _h; y += 50) {
      for (var x = 0; x < _w; x += 50) {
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
    expect(await _detect(image), isNull);
  });

  test('returns null for an L-shaped region a quad cannot describe', () async {
    const lShape = [
      NormPoint(0.1, 0.1),
      NormPoint(0.5, 0.1),
      NormPoint(0.5, 0.5),
      NormPoint(0.9, 0.5),
      NormPoint(0.9, 0.9),
      NormPoint(0.1, 0.9),
    ];
    expect(await _detect(_scene(lShape)), isNull);
  });

  test(
    'returns null for a hexagon, whose best quad leaves out too much',
    () async {
      expect(await _detect(_scene(_regularPolygon(6, 230))), isNull);
    },
  );

  test('returns null for a C-shaped region whose hull is a quad', () async {
    final image = _block(
      _scene(_axisAligned),
      40,
      x0: 0.5,
      y0: 0.35,
      x1: 0.8,
      y1: 0.65,
    );
    expect(await _detect(image), isNull);
  });

  group('returns null for a page-free shape a quad only loosely fits', () {
    test('a circle', () async {
      expect(await _detect(_scene(_regularPolygon(180, 180))), isNull);
    });

    test('a regular octagon', () async {
      final octagon = _regularPolygon(8, 270, phase: math.pi / 8);
      expect(await _detect(_scene(octagon)), isNull);
    });

    test('a square with chamfered corners', () async {
      const c = 0.14;
      const chamfered = [
        NormPoint(0.2 + c, 0.2),
        NormPoint(0.8 - c, 0.2),
        NormPoint(0.8, 0.2 + c * 0.75),
        NormPoint(0.8, 0.8 - c * 0.75),
        NormPoint(0.8 - c, 0.8),
        NormPoint(0.2 + c, 0.8),
        NormPoint(0.2, 0.8 - c * 0.75),
        NormPoint(0.2, 0.2 + c * 0.75),
      ];
      expect(await _detect(_scene(chamfered)), isNull);
    });

    test('a square with two opposite corners chamfered', () async {
      const c = 0.11;
      const chamfered = [
        NormPoint(0.2 + c, 0.2),
        NormPoint(0.8, 0.2),
        NormPoint(0.8, 0.8 - c * 0.75),
        NormPoint(0.8 - c, 0.8),
        NormPoint(0.2, 0.8),
        NormPoint(0.2, 0.2 + c * 0.75),
      ];
      expect(await _detect(_scene(chamfered)), isNull);
    });
  });

  test('finds a page with a small folded corner', () async {
    const folded = [
      NormPoint(0.25, 0.2),
      NormPoint(0.65, 0.21),
      NormPoint(0.75, 0.3),
      NormPoint(0.73, 0.75),
      NormPoint(0.27, 0.73),
    ];
    expect(await _detect(_scene(folded)), isNotNull);
  });

  test('finds a page whose top and right edges bow 10 px', () async {
    // The fitted corners sit 0.016 off, beyond _tolerance, before and after the outline gate.
    expect(await _detect(_scene(_bowed(10))), isNotNull);
  });

  test('returns null for a page whose top and right edges bow 30 px', () async {
    expect(await _detect(_scene(_bowed(30))), isNull);
  });

  test('returns null when page and background barely differ', () async {
    expect(
      await _detect(_scene(_skewed, background: 250, pageGrey: 238)),
      isNull,
    );
  });

  test('returns null when the page covers too little of the frame', () async {
    const small = [
      NormPoint(0.35, 0.35),
      NormPoint(0.65, 0.35),
      NormPoint(0.65, 0.65),
      NormPoint(0.35, 0.65),
    ];
    expect(await _detect(_scene(small)), isNull);
  });

  test('returns null for a triangle, which is not page-shaped', () async {
    const triangle = [
      NormPoint(0.1, 0.9),
      NormPoint(0.5, 0.05),
      NormPoint(0.9, 0.9),
    ];
    expect(await _detect(_scene(triangle)), isNull);
  });

  test('reports corners in the upright image of an EXIF-rotated JPEG', () async {
    final upright = _scene(_skewed);
    // Orientation 6 means the viewer rotates the stored pixels 90 degrees clockwise.
    final stored = img.copyRotate(upright, angle: -90)
      ..exif.imageIfd.orientation = 6;
    await _expectCorners(stored, _skewed);
  });

  test('finds the page in a camera-size EXIF-rotated 3072x4080 JPEG', () async {
    final upright = _scene(_skewed, width: 3072, height: 4080);
    final stored = img.copyRotate(upright, angle: -90)
      ..exif.imageIfd.orientation = 6;
    await _expectCorners(stored, _skewed);
  });

  test('finds a light grey page on a white background', () async {
    await _expectCorners(
      _scene(_skewed, background: 250, pageGrey: 205),
      _skewed,
    );
  });

  test('throws CornerImageException for a missing file', () {
    expect(
      const ImageCornerDetector().detect('${_dir.path}/missing.jpg'),
      throwsA(isA<CornerImageException>()),
    );
  });

  test(
    'throws CornerImageException for a PNG, which a camera never writes',
    () {
      final file = File('${_dir.path}/page.png')
        ..writeAsBytesSync(img.encodePng(_scene(_skewed)));
      expect(
        const ImageCornerDetector().detect(file.path),
        throwsA(isA<CornerImageException>()),
      );
    },
  );

  group('throws CornerImageException for a damaged Huffman table', () {
    test('whose code counts overrun the segment', () {
      final bytes = _damagedHuffmanTable(offset: 5, value: 0xFF);
      expect(() => img.decodeJpg(bytes), throwsRangeError);
      expect(
        const ImageCornerDetector().detect(_saveBytes(bytes)),
        throwsA(isA<CornerImageException>()),
      );
    });

    test('whose id matches no component', () {
      final bytes = _damagedHuffmanTable(offset: 4, value: 0x01);
      expect(() => img.decodeJpg(bytes), throwsA(isA<TypeError>()));
      expect(
        const ImageCornerDetector().detect(_saveBytes(bytes)),
        throwsA(isA<CornerImageException>()),
      );
    });
  });

  test('throws CornerImageException for an undecodable file', () {
    final file = File('${_dir.path}/garbage.jpg')
      ..writeAsStringSync('not an image');
    expect(
      const ImageCornerDetector().detect(file.path),
      throwsA(isA<CornerImageException>()),
    );
  });
}
