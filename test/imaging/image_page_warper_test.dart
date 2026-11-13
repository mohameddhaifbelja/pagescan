import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:pagescan/core/model/corners.dart';
import 'package:pagescan/core/model/norm_point.dart';
import 'package:pagescan/core/model/page_size.dart';
import 'package:pagescan/core/model/scan_filter.dart';
import 'package:pagescan/imaging/homography.dart';
import 'package:pagescan/imaging/image_page_warper.dart';

const _bg = (128, 128, 128);
const _tl = (230, 30, 30);
const _tr = (30, 200, 30);
const _br = (30, 30, 230);
const _bl = (230, 220, 30);

/// Paints a page whose quadrants are TL red, TR green, BR blue, BL yellow, seen through [quad].
img.Image _sourceWith(int w, int h, List<(double, double)> quad) {
  final toPage = Homography.between(quad, const [
    (0.0, 0.0),
    (1.0, 0.0),
    (1.0, 1.0),
    (0.0, 1.0),
  ]);
  final image = img.Image(width: w, height: h);
  for (var y = 0; y < h; y++) {
    for (var x = 0; x < w; x++) {
      final (u, v) = toPage.apply(x + 0.5, y + 0.5);
      final inside = u >= 0 && u <= 1 && v >= 0 && v <= 1;
      final c = !inside
          ? _bg
          : v < 0.5
          ? (u < 0.5 ? _tl : _tr)
          : (u < 0.5 ? _bl : _br);
      image.setPixelRgb(x, y, c.$1, c.$2, c.$3);
    }
  }
  return image;
}

Corners _normalized(List<(double, double)> quad, int w, int h) => Corners(
  topLeft: NormPoint(quad[0].$1 / w, quad[0].$2 / h),
  topRight: NormPoint(quad[1].$1 / w, quad[1].$2 / h),
  bottomRight: NormPoint(quad[2].$1 / w, quad[2].$2 / h),
  bottomLeft: NormPoint(quad[3].$1 / w, quad[3].$2 / h),
);

void main() {
  late Directory dir;
  const warper = ImagePageWarper();

  setUp(() => dir = Directory.systemTemp.createTempSync('warp_test'));
  tearDown(() => dir.deleteSync(recursive: true));

  String write(img.Image image) {
    final path = '${dir.path}/src.jpg';
    File(path).writeAsBytesSync(img.encodeJpg(image, quality: 95));
    return path;
  }

  Future<img.Image> run(
    String src,
    Corners corners,
    PixelSize size, [
    ScanFilter filter = ScanFilter.original,
  ]) async {
    final out = '${dir.path}/out.jpg';
    await warper.warp(
      sourcePath: src,
      corners: corners,
      output: size,
      filter: filter,
      outputPath: out,
    );
    return img.decodeJpg(File(out).readAsBytesSync())!;
  }

  void expectColour(img.Image out, double u, double v, (int, int, int) c) {
    final p = out.getPixel((u * out.width).floor(), (v * out.height).floor());
    final at = '($u, $v)';
    expect(p.r.toInt(), closeTo(c.$1, 30), reason: 'red at $at');
    expect(p.g.toInt(), closeTo(c.$2, 30), reason: 'green at $at');
    expect(p.b.toInt(), closeTo(c.$3, 30), reason: 'blue at $at');
  }

  void expectQuadrants(img.Image out, [double near = 0.1]) {
    expectColour(out, near, near, _tl);
    expectColour(out, 1 - near, near, _tr);
    expectColour(out, 1 - near, 1 - near, _br);
    expectColour(out, near, 1 - near, _bl);
  }

  test(
    'axis-aligned quad becomes exactly the requested size, unrotated',
    () async {
      const quad = [(40.0, 30.0), (260.0, 30.0), (260.0, 170.0), (40.0, 170.0)];
      final src = write(_sourceWith(300, 200, quad));
      final out = await run(
        src,
        _normalized(quad, 300, 200),
        const PixelSize(150, 212),
      );
      expect((out.width, out.height), (150, 212));
      expectQuadrants(out);
    },
  );

  test('perspective-skewed quad is rectified with a projective map', () async {
    const quad = [(140.0, 20.0), (270.0, 30.0), (390.0, 285.0), (10.0, 270.0)];
    final src = write(_sourceWith(400, 300, quad));
    final out = await run(
      src,
      _normalized(quad, 400, 300),
      const PixelSize(120, 170),
    );
    expect((out.width, out.height), (120, 170));
    // Just inside the quadrant borders: a bilinear quad map drifts across them.
    expectQuadrants(out, 0.42);
  });

  test('honours EXIF orientation of the source', () async {
    const quad = [(0.0, 0.0), (200.0, 0.0), (200.0, 300.0), (0.0, 300.0)];
    final upright = _sourceWith(200, 300, quad);
    // Orientation 6 means "rotate 90 degrees clockwise to display".
    final stored = img.copyRotate(upright, angle: -90)
      ..exif.imageIfd.orientation = 6;
    final out = await run(
      write(stored),
      Corners.inset(0),
      const PixelSize(100, 150),
    );
    expectQuadrants(out);
  });

  group('filters', () {
    const quad = [(0.0, 0.0), (200.0, 0.0), (200.0, 300.0), (0.0, 300.0)];

    test('grayscale output has equal channels', () async {
      final src = write(_sourceWith(200, 300, quad));
      final out = await run(
        src,
        Corners.inset(0),
        const PixelSize(100, 150),
        ScanFilter.grayscale,
      );
      for (final p in out) {
        expect((p.r - p.g).abs(), lessThanOrEqualTo(4));
        expect((p.g - p.b).abs(), lessThanOrEqualTo(4));
      }
    });

    test('blackWhite output is near-bimodal under a shadow gradient', () async {
      final page = img.Image(width: 300, height: 200);
      for (final p in page) {
        final paper = 245 - 160 * p.x / 300;
        final ink = p.y % 25 < 5 && p.x % 12 < 7;
        final v = ink ? paper * 0.35 : paper;
        p.setRgb(v, v, v);
      }
      final out = await run(
        write(page),
        Corners.inset(0),
        const PixelSize(300, 200),
        ScanFilter.blackWhite,
      );
      final extreme = out.where((p) => p.r < 50 || p.r > 205).length;
      expect(extreme / (out.width * out.height), greaterThan(0.97));
      expect(out.getPixel(290, 15).r, greaterThan(205), reason: 'shadow');
      expect(out.getPixel(290, 2).r, lessThan(50), reason: 'shadowed ink');
    });
  });

  group('fails loudly', () {
    Future<void> warpTo(String src, Corners corners, PixelSize size) =>
        warper.warp(
          sourcePath: src,
          corners: corners,
          output: size,
          filter: ScanFilter.original,
          outputPath: '${dir.path}/out.jpg',
        );

    Matcher failsWith(WarpFailure reason) =>
        throwsA(isA<WarpException>().having((e) => e.reason, 'reason', reason));

    test('on a missing source', () {
      expect(
        warpTo('${dir.path}/nope.jpg', Corners.inset(), const PixelSize(1, 1)),
        failsWith(WarpFailure.sourceMissing),
      );
    });

    test('on an undecodable source', () {
      final path = '${dir.path}/junk.jpg';
      File(path).writeAsStringSync('not an image');
      expect(
        warpTo(path, Corners.inset(), const PixelSize(1, 1)),
        failsWith(WarpFailure.sourceUndecodable),
      );
    });

    test('on a non-convex quad', () {
      final bowTie = Corners.inset().copyWithCorner(
        1,
        const NormPoint(0.1, 0.9),
      );
      expect(
        warpTo('${dir.path}/any.jpg', bowTie, const PixelSize(1, 1)),
        failsWith(WarpFailure.nonConvexQuad),
      );
    });

    for (final bad in [double.nan, double.infinity]) {
      test('on a $bad corner coordinate', () {
        final corners = Corners.inset().copyWithCorner(2, NormPoint(bad, 0.9));
        expect(
          warpTo('${dir.path}/any.jpg', corners, const PixelSize(1, 1)),
          failsWith(WarpFailure.nonConvexQuad),
        );
      });
    }

    test('on a non-positive output size', () {
      expect(
        warpTo('${dir.path}/any.jpg', Corners.inset(), const PixelSize(0, 10)),
        failsWith(WarpFailure.invalidOutputSize),
      );
    });
  });
}
