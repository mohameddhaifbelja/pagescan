import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pagescan/flatten/page_render.dart';
import 'package:pagescan/imaging/raster.dart';

const _w = 600;
const _h = 800;

typedef _Rgb = (int, int, int);

Raster _page(_Rgb Function(int x, int y) at) {
  final bytes = Uint8List(_w * _h * 3);
  for (var y = 0; y < _h; y++) {
    for (var x = 0; x < _w; x++) {
      final (r, g, b) = at(x, y);
      bytes.setAll((y * _w + x) * 3, [r, g, b]);
    }
  }
  return Raster(_w, _h, 3, bytes);
}

_Rgb _at(Raster r, int x, int y) {
  final k = (y * r.width + x) * 3;
  return (r.bytes[k], r.bytes[k + 1], r.bytes[k + 2]);
}

int _luma(_Rgb c) => (77 * c.$1 + 150 * c.$2 + 29 * c.$3) >> 8;

_Rgb _times(_Rgb c, _Rgb tint) =>
    (c.$1 * tint.$1 ~/ 255, c.$2 * tint.$2 ~/ 255, c.$3 * tint.$3 ~/ 255);

bool _isInk(int x, int y) => y % 40 < 5 && x % 12 < 8 && x > 40 && x < 560;

/// Paper with ink, a red stamp, a blue photo and yellow highlights over a quarter of the page.
_Rgb _content(int x, int y) {
  if (x >= 400 && x < 470 && y >= 600 && y < 670) return (225, 35, 35);
  if (x >= 80 && x < 280 && y >= 420 && y < 620) return (40, 70, 170);
  if (_isInk(x, y)) return (45, 45, 45);
  if (y % 40 >= 10 && y % 40 < 20 && x > 40 && x < 560) return (255, 240, 90);
  return (255, 255, 255);
}

int _median(List<int> values) => (values..sort())[values.length ~/ 2];

void main() {
  test(
    'enhance turns tinted paper the same neutral white and keeps colours',
    () {
      for (final tint in [(242, 228, 175), (200, 215, 245), (170, 160, 150)]) {
        final out = enhance(_page((x, y) => _times(_content(x, y), tint)));
        final paper = [
          for (var y = 22; y < 400; y += 40)
            for (var x = 0; x < _w; x += 5) _at(out, x, y),
        ];
        final medians = [
          _median([for (final p in paper) p.$1]),
          _median([for (final p in paper) p.$2]),
          _median([for (final p in paper) p.$3]),
        ];
        final stamp = _at(out, 435, 635);
        final photo = _at(out, 180, 520);
        final mark = _at(out, 300, 15);
        debugPrint('tint $tint: paper $medians stamp $stamp photo $photo');
        expect(medians, everyElement(greaterThanOrEqualTo(250)));
        expect(
          medians.reduce(math.max) - medians.reduce(math.min),
          lessThan(4),
        );
        expect(stamp.$1 - math.max(stamp.$2, stamp.$3), greaterThan(120));
        expect(photo.$3 - photo.$1, greaterThan(80));
        expect(math.min(mark.$1, mark.$2) - mark.$3, greaterThan(100));
      }
    },
  );

  test('enhance steepens soft edges without raising noise', () {
    final random = math.Random(7);
    double gauss() =>
        math.sqrt(-2 * math.log(1 - random.nextDouble())) *
        math.cos(2 * math.pi * random.nextDouble());
    // A bar fading from paper over 4 px, two clean grey patches, and a noisy grey patch.
    final src = _page((x, y) {
      final double v;
      if (y < 300) {
        v = 240 - 100 * ((x - 200).clamp(0, 4) / 4) * ((y > 100) ? 1 : 0);
      } else if (y < 500) {
        v = x < 300 ? 120 : 140;
      } else if (y < 700 && x >= 100 && x < 500) {
        v = 130 + 2 * gauss();
      } else {
        v = 240;
      }
      final c = v.round().clamp(0, 255);
      return (c, c, c);
    });
    final out = enhance(src);
    final row = [for (var x = 190; x < 220; x++) _luma(_at(out, x, 200))];
    final contrast = row.first - row.last;
    final steepest = [
      for (var i = 1; i < row.length; i++) row[i - 1] - row[i],
    ].reduce(math.max);
    double spread(Raster r) {
      final values = [
        for (var y = 520; y < 680; y++)
          for (var x = 120; x < 480; x++) _luma(_at(r, x, y)).toDouble(),
      ];
      final mean = values.reduce((a, b) => a + b) / values.length;
      final sq = values.map((v) => (v - mean) * (v - mean));
      return math.sqrt(sq.reduce((a, b) => a + b) / values.length);
    }

    final gain = (_luma(_at(out, 400, 400)) - _luma(_at(out, 200, 400))) / 20;
    final expected = gain * spread(src);
    debugPrint(
      'edge: steepest $steepest of $contrast; noise ${spread(out)} vs $expected',
    );
    expect(steepest / contrast, greaterThan(1.25 / 4));
    expect(spread(out), lessThan(1.1 * expected));
  });

  const desk = (90, 70, 50);
  _Rgb paper(int x, int y) => _isInk(x, y) ? (45, 45, 45) : (235, 235, 235);

  final bands = <(String, Raster, bool Function(int, int))>[
    (
      'desk strip along the left side',
      _page((x, y) => x < 16 - 6 * y ~/ _h ? desk : paper(x, y)),
      (x, y) => x < 16 - 6 * y ~/ _h,
    ),
    (
      'desk wedge along the top, 18 px to nothing',
      _page((x, y) => y < 18 - 18 * x / 450 ? desk : paper(x, y)),
      (x, y) => y < 18 - 18 * x / 450,
    ),
    (
      'shadow fading out over 16 px on the right',
      _page((x, y) {
        final edge = 16 - 4 * y ~/ _h;
        if (x < _w - edge) return paper(x, y);
        final v = 80 + 155 * (_w - 1 - x) ~/ edge;
        return (v, v, v);
      }),
      (x, y) => x >= _w - 12,
    ),
  ];
  for (final (name, src, band) in bands) {
    test('enhance whitens a $name', () {
      final out = enhance(src);
      final left = [
        for (var y = 0; y < _h; y += 3)
          for (var x = 0; x < _w; x += 3)
            if (band(x, y)) _luma(_at(out, x, y)),
      ];
      final ink = _luma(_at(out, 50, 82));
      debugPrint('$name: darkest band pixel ${left.reduce(math.min)}');
      expect(left.reduce(math.min), greaterThanOrEqualTo(245));
      expect(ink, lessThan(60), reason: 'text near the band stays');
    });
  }

  final kept = <(String, Raster, int, int)>[
    (
      'photo reaching the left side',
      _page(
        (x, y) => x < 180 && y >= 300 && y < 500 ? (40, 70, 170) : paper(x, y),
      ),
      3,
      400,
    ),
    (
      'table rules reaching both sides',
      _page((x, y) => y % 100 < 3 ? (30, 30, 30) : paper(x, y)),
      2,
      101,
    ),
    (
      'frame rule 6 px inside the bottom',
      _page((x, y) => y >= _h - 9 && y < _h - 6 ? (30, 30, 30) : paper(x, y)),
      300,
      _h - 8,
    ),
    (
      'text touching the left side',
      _page((x, y) => y % 40 < 6 && x % 12 < 8 ? (40, 40, 40) : paper(x, y)),
      2,
      83,
    ),
    (
      'dark panel along the whole left side deeper than a strip',
      _page((x, y) => x < 60 ? (60, 60, 60) : paper(x, y)),
      3,
      400,
    ),
    (
      'header bar across the whole top',
      _page((x, y) => y < 30 ? (40, 40, 40) : paper(x, y)),
      300,
      15,
    ),
    (
      'frame printed on the edge',
      _page(
        (x, y) => x < 4 || y < 4 || x >= _w - 4 || y >= _h - 4
            ? (20, 20, 20)
            : paper(x, y),
      ),
      1,
      400,
    ),
    (
      'bar along the top away from both corners',
      _page(
        (x, y) => y < 30 && x >= 100 && x < 500 ? (40, 40, 40) : paper(x, y),
      ),
      300,
      15,
    ),
    (
      'text row 8 px deep on the left half of the top edge',
      _page(
        (x, y) => y < 8 && x < 300 && x % 12 < 8 ? (40, 40, 40) : paper(x, y),
      ),
      3,
      3,
    ),
    (
      'text row cut by the top edge',
      _page((x, y) => y < 6 && x % 12 < 8 ? (40, 40, 40) : paper(x, y)),
      3,
      3,
    ),
  ];
  for (final (name, src, x, y) in kept) {
    test('enhance keeps a $name', () {
      final out = enhance(src);
      final value = _luma(_at(out, x, y));
      debugPrint('$name: $value at ($x, $y)');
      expect(value, lessThan(120));
    });
  }

  test('enhance caps the gain on a strongly tinted page', () {
    final out = enhance(
      _page((x, y) => _times(_content(x, y), (250, 235, 120))),
    );
    final blue = _at(out, 300, 22).$3;
    debugPrint('gain cap: blue $blue');
    expect(blue, inInclusiveRange(190, 235));
  });

  test('enhance leaves a page white when under 5% of it is paper', () {
    final out = enhance(
      _page(
        (x, y) => y % 80 >= 30 && y % 80 < 33 && x > 60 && x < 500
            ? (250, 220, 60)
            : (30, 40, 80),
      ),
    );
    final blue = _at(out, 300, 60).$3;
    debugPrint('floor: blue $blue');
    expect(blue, lessThan(100));
  });

  test('enhance output is pinned by checksum on two synthetic pages', () {
    int fnv(Raster r) {
      var h = 0x811c9dc5;
      for (final b in r.bytes) {
        h = ((h ^ b) * 0x01000193) & 0xffffffff;
      }
      return h;
    }

    final tinted = enhance(
      _page((x, y) => _times(_content(x, y), (242, 228, 175))),
    );
    final shaded = enhance(
      _page((x, y) {
        final l = 235 - 60 * x ~/ _w;
        final v = _isInk(x, y) ? 45 * l ~/ 255 : l;
        return y < 12 ? (90, 70, 50) : (v, v, v + 8);
      }),
    );
    expect([fnv(tinted), fnv(shaded)], [4221518959, 935422502]);
  });
}
