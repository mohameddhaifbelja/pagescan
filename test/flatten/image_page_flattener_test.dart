import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:pagescan/core/model/corners.dart';
import 'package:pagescan/core/model/norm_point.dart';
import 'package:pagescan/core/model/page_outline.dart';
import 'package:pagescan/core/model/page_size.dart';
import 'package:pagescan/core/model/page_size_choice.dart';
import 'package:pagescan/core/model/scan_filter.dart';
import 'package:pagescan/flatten/image_page_flattener.dart';
import 'package:pagescan/flatten/raster_io.dart';

const _srcW = 800;
const _srcH = 1000;
const _left = 100.0;
const _right = 700.0;
const _top = 120.0;
const _bottom = 900.0;
const _bow = 50.0;
const _lines = [0.1, 0.2, 0.3, 0.4, 0.5, 0.6, 0.7, 0.8, 0.9];

/// How far above its ends a parabola-bowed page rises at [x].
double _parabola(double x) {
  final u = (x - _left) / (_right - _left);
  return _bow * 4 * u * (1 - u);
}

final _outlineSamples = sampleCatmullRom([
  for (final u in [0.0, 0.25, 0.5, 0.75, 1.0])
    NormPoint(u, _parabola(_left + u * (_right - _left))),
], samplesPerSpan: 256);

/// The shared Catmull-Rom curve through the outline's points on [_parabola], as a lift at [x].
double _outlineCurve(double x) {
  final curve = _outlineSamples;
  final at =
      ((x - _left) / (_right - _left)).clamp(0.0, 1.0) * (curve.length - 1);
  final i = at.floor().clamp(0, curve.length - 2);
  return curve[i].y + (curve[i + 1].y - curve[i].y) * (at - i);
}

/// A white page on dark ground whose top, bottom and text lines all rise by [lift] px.
img.Image _bowedPage([double Function(double x) lift = _parabola]) {
  final image = img.Image(width: _srcW, height: _srcH);
  for (var y = 0; y < _srcH; y++) {
    for (var x = 0; x < _srcW; x++) {
      final cx = x + 0.5;
      final v = (y + 0.5 + lift(cx) - _top) / (_bottom - _top);
      final onPage = cx >= _left && cx <= _right && v >= 0 && v <= 1;
      final ink = _lines.any((l) => ((v - l) * (_bottom - _top)).abs() < 2.5);
      final c = !onPage ? 40 : (ink ? 20 : 235);
      image.setPixelRgb(x, y, c, c, c);
    }
  }
  return image;
}

NormPoint _onBow(double u, double baseY) {
  final x = _left + u * (_right - _left);
  return NormPoint(x / _srcW, (baseY - _parabola(x)) / _srcH);
}

PageOutline _bowedOutline() => PageOutline(
  Corners(
    topLeft: _onBow(0, _top),
    topRight: _onBow(1, _top),
    bottomRight: _onBow(1, _bottom),
    bottomLeft: _onBow(0, _bottom),
  ),
  top: [
    for (final u in [0.25, 0.5, 0.75]) _onBow(u, _top),
  ],
  bottom: [
    for (final u in [0.75, 0.5, 0.25]) _onBow(u, _bottom),
  ],
);

/// Ink rows of each text line per column: the darkness-weighted centre row in a band around [expected].
double _lineCentre(img.Image out, int x, double expected) {
  var weight = 0.0;
  var sum = 0.0;
  final band = out.height * 0.04;
  for (var y = (expected - band).floor(); y <= (expected + band).ceil(); y++) {
    final dark = 255 - out.getPixel(x, y).luminance.toDouble();
    if (dark < 80) continue;
    weight += dark;
    sum += dark * (y + 0.5);
  }
  return sum / weight;
}

void main() {
  late Directory dir;
  const flattener = ImagePageFlattener();

  setUp(() => dir = Directory.systemTemp.createTempSync('flatten_test'));
  tearDown(() => dir.deleteSync(recursive: true));

  String write(img.Image image) {
    final path = '${dir.path}/src.png';
    File(path).writeAsBytesSync(img.encodePng(image));
    return path;
  }

  Future<(PixelSize, img.Image)> flatten(
    String src,
    PageOutline outline, [
    PageSizeChoice pageSize = const AutoPageSize(),
  ]) async {
    final out = '${dir.path}/flat.jpg';
    final size = await flattener.flatten(
      sourcePath: src,
      outline: outline,
      pageSize: pageSize,
      outputPath: out,
    );
    return (size, img.decodeJpg(File(out).readAsBytesSync())!);
  }

  /// Flattens a page bowed by [lift] and returns the worst text-line offset from its target row and its worst spread.
  Future<(double, double)> curlResidual(
    double Function(double) lift, {
    int edge = 1,
  }) async {
    final (size, out) = await flatten(write(_bowedPage(lift)), _bowedOutline());
    expect((out.width, out.height), (size.width, size.height));
    for (final y in [edge, out.height - 1 - edge]) {
      for (var x = 0; x < out.width; x += 4) {
        expect(
          out.getPixel(x, y).luminance,
          greaterThan(150),
          reason: 'edge row $y at $x is paper',
        );
      }
    }
    var offset = 0.0;
    var spread = 0.0;
    for (final l in _lines) {
      final expected = l * out.height;
      final rows = [
        for (var x = 4; x < out.width - 4; x += 2)
          _lineCentre(out, x, expected),
      ];
      offset = rows.fold(offset, (m, r) => math.max(m, (r - expected).abs()));
      spread = math.max(spread, rows.reduce(math.max) - rows.reduce(math.min));
    }
    debugPrint(
      'curl residual (${out.width}x${out.height}, bow $_bow px): '
      'lines within ${offset.toStringAsFixed(2)} px of target, '
      'spread ${spread.toStringAsFixed(2)} px',
    );
    return (offset, spread);
  }

  test('text lines along the outline curve come out straight', () async {
    final (offset, spread) = await curlResidual(_outlineCurve);
    expect(offset, lessThan(0.75));
    expect(spread, lessThan(1.25));
  });

  test('text lines along a true parabola stay within the curve fit', () async {
    // Three Catmull-Rom points follow a 50 px parabola to within 1.85 px, which bounds this and the edges.
    final (offset, _) = await curlResidual(_parabola, edge: 3);
    expect(offset, lessThan(2.5));
  });

  test('a straight outline flattens the perspective quad', () async {
    final image = img.Image(width: 400, height: 300);
    img.fill(image, color: img.ColorRgb8(40, 40, 40));
    final quad = Corners(
      topLeft: const NormPoint(0.2, 0.1),
      topRight: const NormPoint(0.8, 0.2),
      bottomRight: const NormPoint(0.9, 0.9),
      bottomLeft: const NormPoint(0.1, 0.8),
    );
    img.fillPolygon(
      image,
      vertices: [for (final p in quad.asList) img.Point(p.x * 400, p.y * 300)],
      color: img.ColorRgb8(230, 30, 30),
    );
    final (_, out) = await flatten(write(image), PageOutline(quad));
    for (final (u, v) in [
      (0.02, 0.02),
      (0.98, 0.02),
      (0.5, 0.5),
      (0.02, 0.98),
      (0.98, 0.98),
    ]) {
      final p = out.getPixel((u * out.width).floor(), (v * out.height).floor());
      expect(p.r, greaterThan(180), reason: 'red at ($u, $v)');
      expect(p.g, lessThan(80), reason: 'red at ($u, $v)');
    }
  });

  test('a fixed page size sets the output proportions', () async {
    final (size, out) = await flatten(
      write(_bowedPage()),
      _bowedOutline(),
      const FixedPageSize(A4()),
    );
    expect(size.width / size.height, closeTo(210 / 297, 0.01));
    expect(out.width, size.width);
  });

  test('an invalid outline throws ArgumentError and writes nothing', () async {
    final src = write(_bowedPage());
    final crossing = PageOutline(
      Corners.inset(0.2),
      top: const [NormPoint(0.5, 0.95)],
    );
    await expectLater(flatten(src, crossing), throwsArgumentError);
    expect(File('${dir.path}/flat.jpg').existsSync(), isFalse);
  });

  test('a missing source fails loudly', () async {
    await expectLater(
      flatten('${dir.path}/nope.jpg', PageOutline(Corners.inset())),
      throwsA(
        isA<FlattenException>().having(
          (e) => e.reason,
          'reason',
          FlattenFailure.sourceMissing,
        ),
      ),
    );
  });

  group('edge cases', () {
    late String src;
    setUp(() => src = write(_bowedPage()));

    Future<void> expectFlattens(PageOutline outline) async {
      final (size, out) = await flatten(src, outline);
      expect(size.width, greaterThan(0));
      expect((out.width, out.height), (size.width, size.height));
    }

    test(
      'outline on the image border',
      () => expectFlattens(PageOutline(Corners.inset(0))),
    );

    test(
      'very small outline',
      () => expectFlattens(PageOutline(Corners.inset(0.499))),
    );

    test(
      'extreme perspective',
      () => expectFlattens(
        PageOutline(
          Corners(
            topLeft: const NormPoint(0.45, 0.0),
            topRight: const NormPoint(0.55, 0.0),
            bottomRight: const NormPoint(1.0, 1.0),
            bottomLeft: const NormPoint(0.0, 1.0),
          ),
        ),
      ),
    );

    test(
      '3 control points on every side',
      () => expectFlattens(
        PageOutline(
          Corners.inset(0.1),
          top: const [
            NormPoint(0.3, 0.08),
            NormPoint(0.5, 0.06),
            NormPoint(0.7, 0.08),
          ],
          right: const [
            NormPoint(0.92, 0.3),
            NormPoint(0.93, 0.5),
            NormPoint(0.92, 0.7),
          ],
          bottom: const [
            NormPoint(0.7, 0.92),
            NormPoint(0.5, 0.94),
            NormPoint(0.3, 0.92),
          ],
          left: const [
            NormPoint(0.08, 0.7),
            NormPoint(0.07, 0.5),
            NormPoint(0.08, 0.3),
          ],
        ),
      ),
    );
  });

  group('render', () {
    late String flat;
    setUp(() {
      final page = img.Image(width: 60, height: 40);
      img.fill(page, color: img.ColorRgb8(200, 200, 200));
      img.fillRect(
        page,
        x1: 0,
        y1: 0,
        x2: 29,
        y2: 39,
        color: img.ColorRgb8(220, 30, 30),
      );
      flat = '${dir.path}/flat.jpg';
      File(flat).writeAsBytesSync(img.encodeJpg(page, quality: 100));
    });

    Future<img.Image> render(ScanFilter filter, int turns, [int? max]) async {
      final out = '${dir.path}/shown.jpg';
      await flattener.render(
        flatPath: flat,
        filter: filter,
        quarterTurns: turns,
        outputPath: out,
        maxDimension: max,
      );
      return img.decodeJpg(File(out).readAsBytesSync())!;
    }

    test('writes the page turned clockwise', () async {
      final out = await render(ScanFilter.original, 1);
      expect((out.width, out.height), (40, 60));
      expect(
        out.getPixel(20, 5).r,
        greaterThan(180),
        reason: 'left half now on top',
      );
      expect(out.getPixel(20, 55).r, lessThan(215));
      expect(out.getPixel(20, 55).g, greaterThan(150));
    });

    test('writes a small preview when asked', () async {
      final out = await render(ScanFilter.enhance, 0, 15);
      expect((out.width, out.height), (15, 10));
    });

    test('writes grayscale as neutral RGB', () async {
      final p = (await render(ScanFilter.grayscale, 0)).getPixel(5, 5);
      expect((p.r - p.b).abs(), lessThan(4));
    });

    test('rejects a turn outside 0..3 before touching files', () async {
      final out = '${dir.path}/shown.jpg';
      final job = flattener.render(
        flatPath: flat,
        filter: ScanFilter.original,
        quarterTurns: 4,
        outputPath: out,
      );
      await expectLater(job, throwsRangeError);
      expect(File(out).existsSync(), isFalse);
    });
  });

  group('preview cache', () {
    late String flat;
    late String preview;
    setUp(() {
      final page = img.Image(width: 2400, height: 1200);
      for (var x = 0; x < 2400; x++) {
        final v = 255 * x ~/ 2400;
        img.drawLine(
          page,
          x1: x,
          y1: 0,
          x2: x,
          y2: 1199,
          color: img.ColorRgb8(v, 120, 255 - v),
        );
      }
      flat = '${dir.path}/page.jpg';
      File(flat).writeAsBytesSync(img.encodeJpg(page));
      preview = ImagePageFlattener.previewPathFor(flat);
    });

    Future<img.Image> render({int? max}) async {
      final out = '${dir.path}/shown.jpg';
      await flattener.render(
        flatPath: flat,
        filter: ScanFilter.original,
        quarterTurns: 0,
        outputPath: out,
        maxDimension: max,
      );
      return img.decodeJpg(File(out).readAsBytesSync())!;
    }

    void writeBlackPreview({required bool stale}) {
      File(
        preview,
      ).writeAsBytesSync(img.encodeJpg(img.Image(width: 160, height: 80)));
      final flatTime = File(flat).lastModifiedSync();
      File(
        preview,
      ).setLastModifiedSync(flatTime.add(Duration(seconds: stale ? -60 : 60)));
    }

    bool isBlack(img.Image i) =>
        i.getPixel(i.width ~/ 2, i.height ~/ 2).luminance < 20;

    test('flatten writes a preview next to the flat page', () async {
      final out = '${dir.path}/flat.jpg';
      final size = await flattener.flatten(
        sourcePath: write(_bowedPage()),
        outline: _bowedOutline(),
        pageSize: const AutoPageSize(),
        outputPath: out,
      );
      final small = img.decodeJpg(
        File(ImagePageFlattener.previewPathFor(out)).readAsBytesSync(),
      )!;
      expect((small.width, small.height), (size.width, size.height));
    });

    test('flatten shrinks the preview of a large page to 1600 px', () async {
      final out = '${dir.path}/large.jpg';
      final size = await flattener.flatten(
        sourcePath: flat,
        outline: PageOutline(Corners.inset(0.01)),
        pageSize: const AutoPageSize(),
        outputPath: out,
      );
      final small = img.decodeJpg(
        File(ImagePageFlattener.previewPathFor(out)).readAsBytesSync(),
      )!;
      expect(size.width, greaterThan(1600));
      expect(math.max(small.width, small.height), 1600);
    });

    test(
      'a missing preview is built at 1600 px and gives the same picture',
      () async {
        final shown = await render(max: 400);
        final built = img.decodeJpg(File(preview).readAsBytesSync())!;
        expect((built.width, built.height), (1600, 800));
        expect((shown.width, shown.height), (400, 200));
        final direct = img.copyResize(
          img.decodeJpg(File(flat).readAsBytesSync())!,
          width: 400,
          height: 200,
          interpolation: img.Interpolation.average,
        );
        for (final x in [20, 120, 200, 280, 380]) {
          final a = shown.getPixel(x, 100);
          final b = direct.getPixel(x, 100);
          expect(
            (a.r - b.r).abs() + (a.g - b.g).abs() + (a.b - b.b).abs(),
            lessThan(12),
            reason: 'x=$x',
          );
        }
      },
    );

    test('a fresh preview is used for small renders only', () async {
      writeBlackPreview(stale: false);
      expect(isBlack(await render(max: 400)), isTrue, reason: 'read the cache');
      expect(
        isBlack(await render()),
        isFalse,
        reason: 'full size reads the flat page',
      );
      expect(
        isBlack(await render(max: 2000)),
        isFalse,
        reason: 'over 1600 reads the flat page',
      );
    });

    test('an empty or cut-off preview is rebuilt', () async {
      final good = await render(max: 400);
      final whole = File(preview).readAsBytesSync();
      for (final keep in [0.0, 0.5, 0.9]) {
        File(
          preview,
        ).writeAsBytesSync(whole.sublist(0, (whole.length * keep).round()));
        File(preview).setLastModifiedSync(
          File(flat).lastModifiedSync().add(const Duration(seconds: 60)),
        );
        final shown = await render(max: 400);
        final a = shown.getPixel(395, 195);
        final b = good.getPixel(395, 195);
        expect(
          (a.r - b.r).abs() + (a.g - b.g).abs() + (a.b - b.b).abs(),
          lessThan(12),
          reason: 'kept $keep of the preview',
        );
        final rebuilt = File(preview).readAsBytesSync();
        expect(rebuilt.sublist(rebuilt.length - 2), [0xFF, 0xD9]);
      }
    });

    test('a stale preview is rebuilt', () async {
      writeBlackPreview(stale: true);
      expect(isBlack(await render(max: 400)), isFalse);
      expect(isBlack(img.decodeJpg(File(preview).readAsBytesSync())!), isFalse);
    });
  });

  test('an invalid outline fails the returned future', () {
    final job = flattener.flatten(
      sourcePath: '${dir.path}/any.jpg',
      outline: PageOutline(
        Corners.inset(0.2),
        top: const [NormPoint(0.5, 0.95)],
      ),
      pageSize: const AutoPageSize(),
      outputPath: '${dir.path}/flat.jpg',
    );
    return job.then<void>(
      (_) => fail('flatten succeeded'),
      onError: (Object e) => expect(e, isArgumentError),
    );
  });

  test('jobs on separate instances share one queue', () async {
    final flat = '${dir.path}/flat.jpg';
    File(
      flat,
    ).writeAsBytesSync(img.encodeJpg(img.Image(width: 600, height: 400)));
    final first = flattener.render(
      flatPath: flat,
      filter: ScanFilter.original,
      quarterTurns: 0,
      outputPath: '${dir.path}/a.jpg',
    );
    // Reads what the first job writes, so it only succeeds if it starts after the first ends.
    final second = ImagePageFlattener().render(
      flatPath: '${dir.path}/a.jpg',
      filter: ScanFilter.original,
      quarterTurns: 0,
      outputPath: '${dir.path}/b.jpg',
    );
    await first;
    await second;
    expect(File('${dir.path}/b.jpg').existsSync(), isTrue);
  });

  test('a failed flatten does not hold up the next job', () async {
    final failed = flattener.flatten(
      sourcePath: '${dir.path}/nope.jpg',
      outline: PageOutline(Corners.inset()),
      pageSize: const AutoPageSize(),
      outputPath: '${dir.path}/never.jpg',
    );
    final next = flattener.flatten(
      sourcePath: write(_bowedPage()),
      outline: PageOutline(Corners.inset()),
      pageSize: const AutoPageSize(),
      outputPath: '${dir.path}/flat.jpg',
    );
    await expectLater(failed, throwsA(isA<FlattenException>()));
    expect((await next).width, greaterThan(0));
  });
}
