import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:opencv_dart/opencv_dart.dart' as cv;
import 'package:pagescan/detect/cv_trace.dart';
import 'package:pagescan/detect/polygon.dart';

const _w = 600;
const _h = 800;
const _page = [(0.25, 0.12), (0.82, 0.2), (0.74, 0.9), (0.14, 0.8)];

/// A light page polygon through normalised [_page] points on a dark desk.
img.Image _scene({int width = _w, int height = _h}) => img.fillPolygon(
  img.fill(
    img.Image(width: width, height: height),
    color: img.ColorRgb8(40, 40, 40),
  ),
  vertices: [for (final (x, y) in _page) img.Point(x * width, y * height)],
  color: img.ColorRgb8(245, 245, 245),
);

String _save(img.Image image, String name) => (File(
  '${_dir.path}/$name.jpg',
)..writeAsBytesSync(img.encodeJpg(image))).path;

late Directory _dir;

String _saveBytes(List<int> bytes, String name) =>
    (File('${_dir.path}/$name.jpg')..writeAsBytesSync(bytes)).path;

/// Resident memory of this process in kB, from /proc.
int _rssKb() => int.parse(
  File('/proc/self/status')
      .readAsLinesSync()
      .firstWhere((l) => l.startsWith('VmRSS'))
      .split(RegExp(r'\s+'))[1],
);

/// A 360 x 480 blocky texture that traces into a few hundred small contours.
Uint8List _clutter() {
  final random = Random(1);
  return Uint8List.fromList([
    for (var y = 0; y < 480; y++)
      for (var x = 0; x < 360; x++)
        (x ~/ 6 + y ~/ 6) % 3 == 0 || random.nextInt(9) == 0 ? 200 : 60,
  ]);
}

void main() {
  setUpAll(() => _dir = Directory.systemTemp.createTempSync('cv_trace'));
  tearDownAll(() => _dir.deleteSync(recursive: true));

  group('readColor', () {
    test('reads a small photo at full size', () {
      final image = readColor(_save(_scene(), 'small'))!;
      expect((image.cols, image.rows), (_w, _h));
      image.dispose();
    });

    test('lets the decoder shrink a camera-size photo by four', () {
      final path = _save(_scene(width: 3072, height: 4080), 'big');
      final image = readColor(path)!;
      expect((image.cols, image.rows), (768, 1020));
      image.dispose();
    });

    test('turns an EXIF-rotated photo upright', () {
      // Orientation 6 means the viewer rotates the stored pixels 90 degrees clockwise.
      final stored = img.copyRotate(_scene(), angle: -90)
        ..exif.imageIfd.orientation = 6;
      final color = readColor(_save(stored, 'rotated'))!;
      expect((color.cols, color.rows), (_w, _h));
      final topLeftOfPage =
          color.data[((0.13 * _h).round() * _w + (0.26 * _w).round()) * 3];
      expect(topLeftOfPage, greaterThan(200));
      color.dispose();
    });

    test(
      'gives null for a JPEG cut short, which the decoder would half-read',
      () {
        final bytes = img.encodeJpg(_scene());
        final cut = File('${_dir.path}/cut.jpg')
          ..writeAsBytesSync(bytes.sublist(0, (bytes.length * 0.4).round()));
        expect(readColor(cut.path), isNull);
      },
    );

    test('reads a JPEG padded with zero bytes after its end marker', () {
      final padded = File(
        '${_dir.path}/padded.jpg',
      )..writeAsBytesSync([...img.encodeJpg(_scene()), ...List.filled(512, 0)]);
      final image = readColor(padded.path)!;
      expect((image.cols, image.rows), (_w, _h));
      image.dispose();
    });

    group('reads a photo with data after the image, as the plain file', () {
      final plain = img.encodeJpg(_scene());
      final random = Random(3);
      List<int> noise(int n) => [
        for (var i = 0; i < n; i++) random.nextInt(256),
      ];
      final trailers = {
        'a Motion Photo video': () => [
          ...plain,
          ...'ftypmp42'.codeUnits,
          ...noise(2 << 20),
        ],
        'a gain map and a trailer': () => [
          ...plain,
          ...img.encodeJpg(img.Image(width: 64, height: 80)),
          ...noise(4096),
        ],
        'a SEF trailer': () => [
          ...plain,
          ...'SEFH'.codeUnits,
          ...noise(900),
          ...'SEFT'.codeUnits,
        ],
      };
      for (final MapEntry(key: name, value: bytes) in trailers.entries) {
        test(name, () {
          final reference = readColor(_saveBytes(plain, 'plain'))!;
          final image = readColor(_saveBytes(bytes(), 'trailer'))!;
          expect(image.data, reference.data);
          image.dispose();
          reference.dispose();
        });
      }
    });

    test(
      'gives null for a cut JPEG whose EXIF thumbnail ends with the end marker',
      () {
        final bytes = img.encodeJpg(_scene());
        final thumbnail = img.encodeJpg(img.Image(width: 16, height: 16));
        final app1 = [...'Exif'.codeUnits, 0, 0, ...thumbnail];
        final length = app1.length + 2;
        final withThumbnail = [
          0xFF,
          0xD8,
          0xFF,
          0xE1,
          length >> 8,
          length & 0xFF,
          ...app1,
          ...bytes.sublist(2),
        ];
        final cut = withThumbnail.sublist(
          0,
          (withThumbnail.length * 0.6).round(),
        );
        expect(readColor(_saveBytes(cut, 'thumb_cut')), isNull);
      },
    );

    group('reads a JPEG with stray bytes between header segments:', () {
      final plain = img.encodeJpg(_scene());
      // The APP0 segment the encoder writes first ends here.
      final app0End = 4 + (plain[4] << 8 | plain[5]);
      final cases = {
        'three zero bytes after APP0': [0, 0, 0],
        'fill bytes before the next marker': [0xFF, 0xFF],
      };
      for (final MapEntry(key: name, value: stray) in cases.entries) {
        test(name, () {
          final bytes = [
            ...plain.sublist(0, app0End),
            ...stray,
            ...plain.sublist(app0End),
          ];
          final reference = readColor(_saveBytes(plain, 'plain'))!;
          final image = readColor(_saveBytes(bytes, 'stray'))!;
          expect(image.data, reference.data);
          image.dispose();
          reference.dispose();
        });
      }
    });

    test('gives null for JPEGs with no scan', () {
      final plain = img.encodeJpg(_scene());
      final scan = [
        for (var i = 0; i + 1 < plain.length; i++)
          if (plain[i] == 0xFF && plain[i + 1] == 0xDA) i,
      ].first;
      final files = {
        'no_scan': [...plain.sublist(0, scan), 0xFF, 0xD9],
        'soi_eoi': [0xFF, 0xD8, 0xFF, 0xD9],
        'short_app1': [0xFF, 0xD8, 0xFF, 0xE1, 0x00, 0x01, 0xFF, 0xD9],
      };
      for (final MapEntry(key: name, value: bytes) in files.entries) {
        expect(readColor(_saveBytes(bytes, name)), isNull, reason: name);
      }
    });

    test('gives null for a file that is not an image', () {
      final file = File('${_dir.path}/notes.jpg')..writeAsStringSync('text');
      expect(readColor(file.path), isNull);
    });
  });

  test('grayFromLuma drops the row padding', () {
    final bytes = Uint8List.fromList([1, 2, 9, 3, 4, 9]);
    final gray = grayFromLuma(bytes, 2, 2, 3);
    expect(gray.data, [1, 2, 3, 4]);
    gray.dispose();
  });

  test('traceGray finds the page edges and a boundary around them', () {
    final image = readColor(_save(_scene(), 'trace'))!;
    final gray = cv.cvtColor(image, cv.COLOR_BGR2GRAY);
    image.dispose();
    final trace = traceGray(gray);
    gray.dispose();
    expect(trace.edges.width, _w);
    expect(trace.edges.hasEdgeNear(const Pt(315, 127)), isTrue);
    expect(trace.edges.hasEdgeNear(const Pt(300, 400)), isFalse);
    final widest = trace.boundaries
        .map(
          (b) => b.map((p) => p.x).reduce(max) - b.map((p) => p.x).reduce(min),
        )
        .reduce(max);
    expect(widest, closeTo((0.82 - 0.14) * 600, 6));
  });

  test('traceGray does not grow native memory on every call', () {
    final gray = grayFromLuma(_clutter(), 360, 480, 360);
    addTearDown(gray.dispose);
    for (var i = 0; i < 50; i++) {
      traceGray(gray);
    }
    final before = _rssKb();
    for (var i = 0; i < 400; i++) {
      traceGray(gray);
    }
    // Leaking each contour wrapper grew about 125 kB per call; allow 30.
    expect(_rssKb() - before, lessThan(400 * 30));
  }, skip: !Platform.isLinux);

  test(
    'dartcv4 resolves to 2.2.2, the version the contour free is written for',
    () {
      final config = File('.dart_tool/package_config.json').readAsStringSync();
      final packages =
          (jsonDecode(config) as Map<String, Object?>)['packages'] as List;
      final dartcv = packages.cast<Map<String, Object?>>().singleWhere(
        (p) => p['name'] == 'dartcv4',
      );
      expect(dartcv['rootUri'], endsWith('/dartcv4-2.2.2'));
    },
  );
}
