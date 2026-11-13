import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pagescan/core/model/scan_filter.dart';
import 'package:pagescan/flatten/page_render.dart';
import 'package:pagescan/imaging/raster.dart';

const _w = 600;
const _h = 800;

bool _isInk(int x, int y) => y % 40 < 5 && x % 12 < 8 && x > 40 && x < 560;
bool _isStamp(int x, int y) => x >= 400 && x < 470 && y >= 600 && y < 670;
bool _isPhoto(int x, int y) => x >= 80 && x < 280 && y >= 420 && y < 620;

/// A page lit from the left: paper falls from 245 to 95 left to right, with ink, a red stamp and a blue photo.
Raster _unevenPage() {
  final bytes = Uint8List(_w * _h * 3);
  for (var y = 0; y < _h; y++) {
    for (var x = 0; x < _w; x++) {
      final light = (245 - 150 * x / _w) / 255;
      final (r, g, b) = _isPhoto(x, y)
          ? (40, 70, 170)
          : _isStamp(x, y)
          ? (225, 35, 35)
          : _isInk(x, y)
          ? (45, 45, 45)
          : (255, 255, 255);
      final k = (y * _w + x) * 3;
      bytes[k] = (r * light).round();
      bytes[k + 1] = (g * light).round();
      bytes[k + 2] = (b * light).round();
    }
  }
  return Raster(_w, _h, 3, bytes);
}

(int, int, int) _at(Raster r, int x, int y) {
  final k = (y * r.width + x) * r.channels;
  return r.channels == 1
      ? (r.bytes[k], r.bytes[k], r.bytes[k])
      : (r.bytes[k], r.bytes[k + 1], r.bytes[k + 2]);
}

int _luma((int, int, int) c) => (77 * c.$1 + 150 * c.$2 + 29 * c.$3) >> 8;

void main() {
  test('enhance evens out a strong lighting gradient', () {
    final page = _unevenPage();
    final out = enhance(page);
    final paper = [
      for (var y = 2; y < _h; y += 7)
        for (var x = 2; x < _w; x += 7)
          if (!_isInk(x, y) && !_isStamp(x, y) && !_isPhoto(x, y))
            _luma(_at(out, x, y)),
    ];
    final before = [_luma(_at(page, 5, 5)), _luma(_at(page, _w - 5, 5))];
    final lo = paper.reduce(math.min);
    final hi = paper.reduce(math.max);
    debugPrint(
      'enhance: paper luma ${before[0]}..${before[1]} before, $lo..$hi after',
    );
    expect(lo, greaterThan(240));
    expect(hi - lo, lessThan(15));
    for (final x in [60, 300, 540]) {
      expect(
        _luma(_at(out, x, 2)),
        lessThan(60),
        reason: 'ink at x=$x stays dark',
      );
    }
  });

  test('enhance keeps a stamp red and a photo blue', () {
    final out = enhance(_unevenPage());
    final (sr, sg, sb) = _at(out, 435, 635);
    expect(sr, greaterThan(200));
    expect(math.max(sg, sb), lessThan(80));
    final (pr, pg, pb) = _at(out, 180, 520);
    debugPrint('enhance: photo pixel ($pr, $pg, $pb), stamp ($sr, $sg, $sb)');
    expect(pb - pr, greaterThan(80), reason: 'photo still blue');
    expect(_luma((pr, pg, pb)), lessThan(160), reason: 'photo not blown out');
  });

  Raster page(int w, int h, (int, int, int) Function(int x, int y) at) {
    final bytes = Uint8List(w * h * 3);
    for (var y = 0; y < h; y++) {
      for (var x = 0; x < w; x++) {
        final (r, g, b) = at(x, y);
        bytes.setAll((y * w + x) * 3, [r, g, b]);
      }
    }
    return Raster(w, h, 3, bytes);
  }

  test('enhance keeps a photo that fills most of the page', () {
    bool inPhoto(int x, int y) => x >= 30 && x < 570 && y >= 40 && y < 760;
    final out = enhance(
      page(_w, _h, (x, y) => inPhoto(x, y) ? (38, 90, 120) : (235, 235, 235)),
    );
    final margin = _luma(_at(out, 10, 10));
    final photo = _at(out, 300, 400);
    debugPrint('photo-heavy: margin $margin, photo $photo');
    expect(margin, greaterThanOrEqualTo(250));
    expect(_luma(photo), lessThan(160), reason: 'photo not blown out');
    expect(photo.$3, greaterThan(photo.$1), reason: 'photo still blue-green');
  });

  test('enhance keeps a dark page dark under a thin paper strip', () {
    final out = enhance(
      page(_w, _h, (x, y) => y < 16 ? (240, 240, 240) : (63, 63, 63)),
    );
    final dark = _luma(_at(out, 300, 500));
    debugPrint('top strip: dark area $dark');
    expect(dark, lessThan(100));
  });

  test('enhance keeps a light pencil line visible', () {
    final out = enhance(
      page(_w, _h, (x, y) => y % 50 < 3 ? (215, 215, 215) : (240, 240, 240)),
    );
    final paper = _luma(_at(out, 300, 25));
    final pencil = _luma(_at(out, 300, 101));
    debugPrint('pencil: $pencil on paper $paper');
    expect(paper, 255);
    expect(paper - pencil, greaterThanOrEqualTo(20));
  });

  test('enhance copes with pages smaller than its grid', () {
    for (final (w, h) in [(1, 1), (2, 40), (5, 5)]) {
      final out = enhance(
        Raster(w, h, 3, Uint8List(w * h * 3)..fillRange(0, w * h * 3, 200)),
      );
      expect(out.bytes, everyElement(255));
    }
  });

  test('rotation turns clockwise in quarter steps', () {
    // 3 x 2 gray: row 0 = 1 2 3, row 1 = 4 5 6.
    final src = Raster(3, 2, 1, Uint8List.fromList([1, 2, 3, 4, 5, 6]));
    final one = rotateClockwise(src, 1);
    expect((one.width, one.height), (2, 3));
    expect(one.bytes, [4, 1, 5, 2, 6, 3]);
    expect(rotateClockwise(src, 2).bytes, [6, 5, 4, 3, 2, 1]);
    final three = rotateClockwise(src, 3);
    expect((three.width, three.height), (2, 3));
    expect(three.bytes, [3, 6, 2, 5, 1, 4]);
    expect(identical(rotateClockwise(src, 0), src), isTrue);
    expect(() => rotateClockwise(src, 4), throwsRangeError);
  });

  test('shrinkToFit averages down to the longest side and never enlarges', () {
    final src = Raster(
      4,
      2,
      1,
      Uint8List.fromList([0, 100, 200, 200, 0, 100, 200, 200]),
    );
    final out = shrinkToFit(src, 2);
    expect((out.width, out.height), (2, 1));
    expect(out.bytes, [50, 200]);
    expect(identical(shrinkToFit(src, 10), src), isTrue);
    expect(() => shrinkToFit(src, 0), throwsArgumentError);
  });

  test('renderPage applies each filter after shrinking and before turning', () {
    final page = _unevenPage();
    final preview = renderPage(page, ScanFilter.original, 1, maxDimension: 200);
    expect((preview.width, preview.height), (200, 150));
    expect(renderPage(page, ScanFilter.original, 0).bytes, page.bytes);
    final gray = renderPage(page, ScanFilter.grayscale, 0);
    expect(gray.channels, 1);
    final bw = renderPage(page, ScanFilter.blackWhite, 0);
    expect(bw.bytes.toSet(), {0, 255});
    expect(renderPage(page, ScanFilter.enhance, 2).channels, 3);
  });
}
