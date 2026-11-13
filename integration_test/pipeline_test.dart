import 'dart:io';
import 'dart:isolate';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:integration_test/integration_test.dart';
import 'package:pagescan/core/model/corners.dart';
import 'package:pagescan/core/model/norm_point.dart';
import 'package:pagescan/core/model/page_size.dart';
import 'package:pagescan/core/model/scan_filter.dart';
import 'package:pagescan/export/jpeg_pdf_exporter.dart';
import 'package:pagescan/imaging/corner_detector_impl.dart';
import 'package:pagescan/imaging/image_page_warper.dart';
import 'package:pagescan/scan_flow.dart';
import 'package:path_provider/path_provider.dart';

/// Pixel 7 main-camera still size, portrait.
const _photoWidth = 3072;
const _photoHeight = 4080;

const _pages = [
  [
    NormPoint(0.18, 0.12),
    NormPoint(0.83, 0.16),
    NormPoint(0.86, 0.88),
    NormPoint(0.14, 0.84),
  ],
  [
    NormPoint(0.10, 0.08),
    NormPoint(0.90, 0.10),
    NormPoint(0.88, 0.92),
    NormPoint(0.12, 0.90),
  ],
];

/// A light page quad on a dark desk; [sensorRotated] stores it as a phone does.
Future<void> writePhoto(
  String path,
  List<NormPoint> page, {
  required bool sensorRotated,
}) => Isolate.run(() {
  final image = img.Image(width: _photoWidth, height: _photoHeight);
  img.fill(image, color: img.ColorRgb8(40, 40, 40));
  img.fillPolygon(
    image,
    vertices: [
      for (final p in page) img.Point(p.x * _photoWidth, p.y * _photoHeight),
    ],
    color: img.ColorRgb8(240, 240, 235),
  );
  final stored = sensorRotated
      ? (img.copyRotate(image, angle: -90)..exif.imageIfd.orientation = 6)
      : image;
  File(path).writeAsBytesSync(img.encodeJpg(stored, quality: 92));
});

double maxCornerError(Corners actual, List<NormPoint> truth) {
  final expected = Corners.fromUnordered(truth).asList;
  var worst = 0.0;
  for (var i = 0; i < 4; i++) {
    final dx = (actual.asList[i].x - expected[i].x).abs();
    final dy = (actual.asList[i].y - expected[i].y).abs();
    worst = [worst, dx, dy].reduce((a, b) => a > b ? a : b);
  }
  return worst;
}

List<List<double>> mediaBoxes(List<int> pdf) => [
  for (final m in RegExp(
    r'/MediaBox\s*\[([^\]]*)\]',
  ).allMatches(String.fromCharCodes(pdf)))
    m.group(1)!.trim().split(RegExp(r'\s+')).map(double.parse).toList(),
];

Future<T> timed<T>(
  String label,
  Map<String, int> log,
  Future<T> Function() run,
) async {
  debugPrint('pipeline: $label');
  final watch = Stopwatch()..start();
  final result = await run();
  log[label] = watch.elapsedMilliseconds;
  return result;
}

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets(
    'detect, warp and export two pages on the device',
    (_) async {
      final dir = await (await getTemporaryDirectory()).createTemp('pipeline');
      addTearDown(() => dir.delete(recursive: true));
      final timings = <String, int>{};
      const size = A4();
      final pixels = size.toPixels(renderDpi);
      final rendered = <String>[];

      for (final (i, page) in _pages.indexed) {
        final photo = '${dir.path}/photo$i.jpg';
        await timed(
          'photo$i',
          timings,
          () => writePhoto(photo, page, sensorRotated: i == 0),
        );

        final corners = await timed(
          'detect$i',
          timings,
          () => const ImageCornerDetector().detect(photo),
        );
        expect(corners, isNotNull, reason: 'page $i found');
        expect(maxCornerError(corners!, page), lessThan(0.005));

        final out = '${dir.path}/page$i.jpg';
        await timed(
          'warp$i',
          timings,
          () => const ImagePageWarper().warp(
            sourcePath: photo,
            corners: corners,
            output: pixels,
            filter: ScanFilter.grayscale,
            outputPath: out,
          ),
        );
        final warped = img.decodeJpg(File(out).readAsBytesSync())!;
        expect((warped.width, warped.height), (pixels.width, pixels.height));
        rendered.add(out);
      }

      final pdf = '${dir.path}/doc.pdf';
      await timed(
        'export',
        timings,
        () => const JpegPdfExporter().export(
          pageImagePaths: rendered,
          pageSize: size,
          jpegQuality: 80,
          outputPath: pdf,
        ),
      );
      final boxes = mediaBoxes(File(pdf).readAsBytesSync());
      expect(boxes, hasLength(2));
      for (final box in boxes) {
        expect(box[2], closeTo(210 / 25.4 * 72, 0.01));
        expect(box[3], closeTo(297 / 25.4 * 72, 0.01));
      }

      binding.reportData = {'timings_ms': timings};
      debugPrint('pipeline timings ms: $timings');
    },
    timeout: const Timeout(Duration(minutes: 3)),
  );
}
