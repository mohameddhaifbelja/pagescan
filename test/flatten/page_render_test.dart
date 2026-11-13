import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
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

  Raster noisyPaper(int w, int h, int seed, double tilt) {
    final random = math.Random(seed);
    double gauss() =>
        math.sqrt(-2 * math.log(1 - random.nextDouble())) *
        math.cos(2 * math.pi * random.nextDouble());
    final bytes = Uint8List(w * h * 3);
    for (var i = 0; i < w * h; i++) {
      final v = (240 - tilt * (i ~/ w) / h + 4 * gauss()).round().clamp(0, 255);
      bytes.fillRange(i * 3, i * 3 + 3, v);
    }
    final image = img.Image.fromBytes(
      width: w,
      height: h,
      bytes: bytes.buffer,
      numChannels: 3,
    );
    final back = img.decodeJpg(img.encodeJpg(image, quality: 95))!;
    return Raster(w, h, 3, back.getBytes(order: img.ChannelOrder.rgb));
  }

  int darkestBlock(Raster r) {
    var worst = 255;
    for (var by = 0; by + 50 <= r.height; by += 50) {
      for (var bx = 0; bx + 50 <= r.width; bx += 50) {
        var sum = 0;
        for (var y = by; y < by + 50; y++) {
          for (var x = bx; x < bx + 50; x++) {
            sum += r.bytes[(y * r.width + x) * 3];
          }
        }
        worst = math.min(worst, sum ~/ 2500);
      }
    }
    return worst;
  }

  test('enhance keeps plain noisy paper white', () {
    final worst = [
      for (var seed = 0; seed < 12; seed++)
        darkestBlock(enhance(noisyPaper(300, 400, seed, seed * 2.5))),
      darkestBlock(enhance(noisyPaper(_w, _h, 99, 0))),
    ];
    debugPrint('noisy paper: darkest 50 px block per page $worst');
    expect(worst, everyElement(greaterThanOrEqualTo(250)));
  });

  // (name, page, isPaper, lowest paper luma, content median luma); -1 skips the content check.
  final table = <(String, Raster, bool Function(int, int), int, int)>[
    () {
      bool photo(int x, int y) => x >= 30 && x < 570 && y >= 40 && y < 760;
      return (
        'photo-heavy, lit from left',
        page(_w, _h, (x, y) {
          final l = (245 - 120 * x / _w) / 255;
          final (r, g, b) = photo(x, y) ? (38, 90, 120) : (255, 255, 255);
          return ((r * l).round(), (g * l).round(), (b * l).round());
        }),
        (int x, int y) => !photo(x, y),
        255,
        46,
      );
    }(),
    () {
      bool table(int x, int y) => x >= 60 && x < 540 && y >= 200 && y < 700;
      return (
        'large dark table',
        page(_w, _h, (x, y) {
          if (!table(x, y)) {
            return _isInk(x, y) ? (45, 45, 45) : (235, 235, 235);
          }
          if (y < 260 || (y ~/ 50).isOdd) return (60, 60, 70);
          return (x % 80 < 4 || y % 50 < 4) ? (30, 30, 30) : (200, 200, 200);
        }),
        (int x, int y) => !table(x, y) && !_isInk(x, y),
        255,
        31,
      );
    }(),
    (
      'yellow paper with text',
      page(_w, _h, (x, y) {
        final l = 1 - 0.15 * y / _h;
        final (r, g, b) = _isInk(x, y) ? (40, 40, 40) : (240, 225, 150);
        return ((r * l).round(), (g * l).round(), (b * l).round());
      }),
      (int x, int y) => !_isInk(x, y),
      240,
      -1,
    ),
    (
      'black page, white text',
      page(_w, _h, (x, y) => _isInk(x, y) ? (235, 235, 235) : (20, 20, 20)),
      _isInk,
      255,
      0,
    ),
    () {
      bool band(int x, int y) => (y >= 380 && y < 430) || (x >= 280 && x < 330);
      return (
        'paper only in a cross',
        page(_w, _h, (x, y) => band(x, y) ? (235, 235, 235) : (50, 60, 80)),
        band,
        255,
        29,
      );
    }(),
    () {
      bool band(int x, int y) => y < 60 || x < 60;
      return (
        'paper only along the top and left, photo lightened (limit)',
        page(_w, _h, (x, y) => band(x, y) ? (235, 235, 235) : (50, 60, 80)),
        band,
        255,
        85,
      );
    }(),
    (
      'dark page under a 60 px strip lit from the left, whitened (limit)',
      page(_w, _h, (x, y) {
        final l = (245 - 120 * x / _w) / 255;
        final v = ((y < 60 ? 255 : 63) * l).round();
        return (v, v, v);
      }),
      (int x, int y) => y < 60,
      190,
      158,
    ),
  ];
  for (final (name, src, isPaper, paperMin, content) in table) {
    test('enhance result on $name', () {
      final out = enhance(src);
      final paper = <int>[], rest = <int>[];
      for (var y = 1; y < _h; y += 3) {
        for (var x = 1; x < _w; x += 3) {
          (isPaper(x, y) ? paper : rest).add(_luma(_at(out, x, y)));
        }
      }
      rest.sort();
      final median = rest[rest.length ~/ 2];
      debugPrint('$name: paper min ${paper.reduce(math.min)}, content $median');
      expect(paper.reduce(math.min), greaterThanOrEqualTo(paperMin));
      if (content >= 0) expect(median, closeTo(content, 8));
    });
  }

  // A 600x800 page with per-pixel grey noise of [sigma], saved as a JPEG of [quality] when noisy.
  Raster shot(
    (double, double, double) Function(int x, int y) at, {
    double sigma = 0,
    int quality = 95,
    int seed = 1,
  }) {
    final random = math.Random(seed);
    double gauss() =>
        math.sqrt(-2 * math.log(1 - random.nextDouble())) *
        math.cos(2 * math.pi * random.nextDouble());
    final bytes = Uint8List(_w * _h * 3);
    for (var y = 0; y < _h; y++) {
      for (var x = 0; x < _w; x++) {
        final (r, g, b) = at(x, y);
        final n = sigma == 0 ? 0.0 : sigma * gauss();
        final k = (y * _w + x) * 3;
        bytes[k] = (r + n).round().clamp(0, 255);
        bytes[k + 1] = (g + n).round().clamp(0, 255);
        bytes[k + 2] = (b + n).round().clamp(0, 255);
      }
    }
    if (sigma == 0) return Raster(_w, _h, 3, bytes);
    final image = img.Image.fromBytes(
      width: _w,
      height: _h,
      bytes: bytes.buffer,
      numChannels: 3,
    );
    final back = img.decodeJpg(img.encodeJpg(image, quality: quality))!;
    return Raster(_w, _h, 3, back.getBytes(order: img.ChannelOrder.rgb));
  }

  // Darkest 50 px block mean over paper at least 2 px from content, and the content median.
  (int, int) paperAndContent(Raster out, bool Function(int, int) content) {
    bool nearContent(int x, int y) {
      for (var dy = -2; dy <= 2; dy++) {
        for (var dx = -2; dx <= 2; dx++) {
          if (content((x + dx).clamp(0, _w - 1), (y + dy).clamp(0, _h - 1))) {
            return true;
          }
        }
      }
      return false;
    }

    var darkest = 255;
    final inside = <int>[];
    for (var by = 0; by + 50 <= _h; by += 50) {
      for (var bx = 0; bx + 50 <= _w; bx += 50) {
        var sum = 0, n = 0;
        for (var y = by; y < by + 50; y++) {
          for (var x = bx; x < bx + 50; x++) {
            final l = _luma(_at(out, x, y));
            if (content(x, y)) {
              if (x.isEven && y.isEven) inside.add(l);
            } else if (!nearContent(x, y)) {
              sum += l;
              n++;
            }
          }
        }
        if (n * 4 >= 2500) darkest = math.min(darkest, sum ~/ n);
      }
    }
    inside.sort();
    return (darkest, inside.isEmpty ? -1 : inside[inside.length ~/ 2]);
  }

  (double, double, double) grey(double v) => (v, v, v);
  (double, double, double) inked(int x, int y, double light) =>
      grey(_isInk(x, y) ? 45 * light / 255 : light);

  test('enhance keeps a page shaded toward its gutter light', () {
    double gutter(int x, int y) => 240 - 100 * math.exp(-y / 120);
    final darkest = [
      for (final (sigma, seed) in [(0.0, 1), (1.0, 1), (1.0, 2), (1.0, 3)])
        paperAndContent(
          enhance(
            shot((x, y) => inked(x, y, gutter(x, y)), sigma: sigma, seed: seed),
          ),
          _isInk,
        ).$1,
    ];
    debugPrint('gutter: darkest paper block, clean then 3 noisy, $darkest');
    expect(darkest, everyElement(greaterThanOrEqualTo(199)));
  });

  // Known limits at their measured results: (name, page, content, darkest paper block, content median).
  final limits = <(String, Raster, bool Function(int, int), int, int)>[
    (
      'dark page under a 16 px strip, noisy',
      shot((x, y) => grey(y < 16 ? 240 : 63), sigma: 4),
      (int x, int y) => y >= 16,
      251,
      153,
    ),
    (
      'dark page under a 16 px strip, slightly noisy',
      shot((x, y) => grey(y < 16 ? 240 : 63), sigma: 1),
      (int x, int y) => y >= 16,
      255,
      163,
    ),
    (
      'plain page shaded toward the gutter, slightly noisy',
      shot(
        (x, y) => grey(240 - 100 * math.exp(-y / 120)),
        sigma: 1,
        seed: 1201,
      ),
      (int x, int y) => false,
      154,
      -1,
    ),
    () {
      bool photo(int x, int y) => y >= 60 && x >= 60;
      return (
        'paper along the top and left, lit from the left',
        shot((x, y) {
          final l = (245 - 120 * x / _w) / 255;
          final (r, g, b) = photo(x, y) ? (50.0, 60.0, 80.0) : grey(235);
          return (r * l, g * l, b * l);
        }),
        photo,
        141,
        75,
      );
    }(),
    (
      'dark page between 60 px strips at top and bottom',
      shot((x, y) => grey(y >= 60 && y < _h - 60 ? 63 : 240)),
      (int x, int y) => y >= 60 && y < _h - 60,
      255,
      135,
    ),
    (
      'hard diagonal shadow',
      shot((x, y) => inked(x, y, x + y > 900 ? 150 : 240)),
      _isInk,
      145,
      6,
    ),
    (
      'soft hand shadow',
      shot(
        (x, y) => inked(
          x,
          y,
          240 - 90 / (1 + math.exp(-(x - 420) / 15)) * (y > 300 ? 1 : 0.3),
        ),
      ),
      _isInk,
      159,
      6,
    ),
  ];
  for (final (name, src, content, paper, inside) in limits) {
    test('enhance limit: $name', () {
      final (darkest, median) = paperAndContent(enhance(src), content);
      debugPrint('limit $name: paper block $darkest, content $median');
      expect(darkest, closeTo(paper, 8));
      expect(median, closeTo(inside, 8));
    });
  }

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
