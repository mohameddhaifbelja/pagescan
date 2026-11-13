import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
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

  group('readGray', () {
    test('reads a small photo at full size', () {
      final gray = readGray(_save(_scene(), 'small'))!;
      expect((gray.cols, gray.rows), (_w, _h));
      gray.dispose();
    });

    test('lets the decoder shrink a camera-size photo by four', () {
      final path = _save(_scene(width: 3072, height: 4080), 'big');
      final gray = readGray(path)!;
      expect((gray.cols, gray.rows), (768, 1020));
      gray.dispose();
    });

    test('turns an EXIF-rotated photo upright', () {
      // Orientation 6 means the viewer rotates the stored pixels 90 degrees clockwise.
      final stored = img.copyRotate(_scene(), angle: -90)
        ..exif.imageIfd.orientation = 6;
      final gray = readGray(_save(stored, 'rotated'))!;
      expect((gray.cols, gray.rows), (_w, _h));
      final topLeftOfPage = gray.at<int>(
        (0.13 * _h).round(),
        (0.26 * _w).round(),
      );
      expect(topLeftOfPage, greaterThan(200));
      gray.dispose();
    });

    test(
      'gives null for a JPEG cut short, which the decoder would half-read',
      () {
        final bytes = img.encodeJpg(_scene());
        final cut = File('${_dir.path}/cut.jpg')
          ..writeAsBytesSync(bytes.sublist(0, (bytes.length * 0.4).round()));
        expect(readGray(cut.path), isNull);
      },
    );

    test('reads a JPEG padded with zero bytes after its end marker', () {
      final padded = File(
        '${_dir.path}/padded.jpg',
      )..writeAsBytesSync([...img.encodeJpg(_scene()), ...List.filled(512, 0)]);
      final gray = readGray(padded.path)!;
      expect((gray.cols, gray.rows), (_w, _h));
      gray.dispose();
    });

    test('gives null for a file that is not an image', () {
      final file = File('${_dir.path}/notes.jpg')..writeAsStringSync('text');
      expect(readGray(file.path), isNull);
    });
  });

  test('grayFromLuma drops the row padding', () {
    final bytes = Uint8List.fromList([1, 2, 9, 3, 4, 9]);
    final gray = grayFromLuma(bytes, 2, 2, 3);
    expect(gray.data, [1, 2, 3, 4]);
    gray.dispose();
  });

  test('traceGray finds the page edges and a boundary around them', () {
    final gray = readGray(_save(_scene(), 'trace'))!;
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
}
