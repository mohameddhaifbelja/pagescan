import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:pagescan/flatten/black_white.dart';
import 'package:pagescan/imaging/raster.dart';

const _w = 600;
const _h = 800;

/// How much of pixel (x, y) the text covers; each letter's right edge is half covered.
double _ink(int x, int y) {
  final inText = y % 40 >= 10 && y % 40 < 16 && x > 40 && x < 560;
  if (inText && x % 12 < 8) return x % 12 == 7 ? 0.5 : 1;
  return 0;
}

bool _faint(int x, int y) => y >= 700 && y < 704 && x > 40 && x < 560;
bool _speck(int x, int y) => x >= 300 && x < 302 && y >= 625 && y < 627;

/// A page lit by [light] (default: paper 240 falling to 140 from the left) with dark text, a light-grey stroke and one speck.
Raster _page({double Function(int x)? light}) {
  final bytes = Uint8List(_w * _h * 3);
  for (var y = 0; y < _h; y++) {
    for (var x = 0; x < _w; x++) {
      final paper = light?.call(x) ?? 240 - 100 * x / _w;
      final cover = _ink(x, y);
      final tone = _faint(x, y)
          ? 0.86
          : _speck(x, y)
          ? 0.5
          : 1 - cover * 0.8;
      bytes.fillRange(
        (y * _w + x) * 3,
        (y * _w + x + 1) * 3,
        (paper * tone).round(),
      );
    }
  }
  return Raster(_w, _h, 3, bytes);
}

void main() {
  final bw = blackWhite(_page());
  int at(int x, int y) => bw.bytes[y * _w + x];

  test('paper goes white and text black under uneven light', () {
    expect(bw.channels, 1);
    expect((bw.width, bw.height), (_w, _h));
    expect(at(20, 300), 255, reason: 'bright paper');
    expect(at(580, 300), 255, reason: 'shadowed paper');
    expect(at(50, 12), lessThan(40), reason: 'bright ink');
    expect(at(542, 12), lessThan(40), reason: 'shadowed ink');
  });

  test('letter edges keep an intermediate gray', () {
    expect(at(55, 12), inExclusiveRange(40, 230));
  });

  test('a light-grey stroke stays visibly darker than the paper', () {
    final stroke = [for (var x = 50; x < 550; x++) at(x, 701)];
    expect(stroke.reduce((a, b) => a + b) / stroke.length, lessThan(200));
  });

  test('an isolated speck on the paper is cleared', () {
    expect(at(300, 625), 255);
  });

  test('a hard-edged shadow goes white and its ink stays black', () {
    final shadow = blackWhite(_page(light: (x) => x < _w ~/ 2 ? 240 : 144));
    int at(int x, int y) => shadow.bytes[y * _w + x];
    expect(at(20, 300), 255, reason: 'lit paper');
    expect(at(580, 300), 255, reason: 'paper in the shadow');
    expect(at(50, 12), lessThan(40), reason: 'lit ink');
    expect(at(542, 12), lessThan(40), reason: 'ink in the shadow');
  });

  test('a dot beside a stroke and a big dark block stay dark', () {
    final page = _page();
    _darken(page, 44, 5, 46, 7, 0.2);
    _darken(page, 568, 300, 598, 330, 0.2);
    final out = blackWhite(page);
    expect(out.bytes[5 * _w + 44], lessThan(128), reason: 'dot near a stroke');
    expect(out.bytes[315 * _w + 583], lessThan(128), reason: 'block');
  });

  test('a nick in a light-gray rule leaves the rule unbroken', () {
    for (final vertical in [false, true]) {
      final bw = blackWhite(_nickedRule(vertical: vertical));
      int at(int x, int y) => bw.bytes[y * 1131 + x];
      final line = [
        for (var d = -6; d < 8; d++)
          vertical ? at(1050, 1000 + d) : at(500 + d, 1000),
      ];
      expect(line, everyElement(lessThan(255)), reason: '$vertical $line');
    }
  });

  test('a speck is cleared beside soft gray text edges that end nearby', () {
    final clean = blackWhite(_speckPage(speck: false));
    final bw = blackWhite(_speckPage(speck: true));
    int at(Raster r, int x, int y) => r.bytes[y * 1131 + x];
    expect(at(bw, 500, 1000), 255);
    expect(at(bw, 501, 1001), 255);
    for (var y = 990; y < 1010; y++) {
      for (var x = 514; x < 516; x++) {
        expect(at(bw, x, y), at(clean, x, y));
        expect(at(bw, x, y), lessThan(255));
      }
    }
  });

  test('a speck with a soft gray halo on clean paper is cleared', () {
    final bw = blackWhite(_haloPage());
    for (var y = 998; y < 1004; y++) {
      expect(
        [for (var x = 498; x < 504; x++) bw.bytes[y * 1131 + x]],
        everyElement(255),
        reason: 'row $y',
      );
    }
  });

  test('a page that is all black returns without throwing', () {
    final black = Raster(300, 400, 3, Uint8List(300 * 400 * 3));
    expect(blackWhite(black).bytes.length, 300 * 400);
  });

  test('a text page whose lower 80 percent is black returns', () {
    final page = _page();
    page.bytes.fillRange(_h * 2 ~/ 10 * _w * 3, page.bytes.length, 0);
    expect(blackWhite(page).bytes.length, _w * _h);
  });

  test('the output of two synthetic pages is pinned', () {
    final shadow = _page();
    for (var y = 0; y < _h; y++) {
      for (var x = _w ~/ 2; x < _w; x++) {
        final k = (y * _w + x) * 3;
        for (var c = 0; c < 3; c++) {
          shadow.bytes[k + c] = (shadow.bytes[k + c] * 0.6).round();
        }
      }
    }
    expect(_checksum(blackWhite(_page())), 662168962);
    expect(_checksum(blackWhite(shadow)), 300959696);
  });
}

/// A 1131 x 1600 page of paper 240 with black bars for ink, a 2-pixel rule of gray 190 and a 2 x 2 nick of gray 100 in it.
Raster _nickedRule({required bool vertical}) {
  const w = 1131;
  const h = 1600;
  final bytes = Uint8List(w * h * 3)..fillRange(0, w * h * 3, 240);
  void fill(int x0, int y0, int x1, int y1, int v) {
    for (var y = y0; y < y1; y++) {
      bytes.fillRange((y * w + x0) * 3, (y * w + x1) * 3, v);
    }
  }

  for (var y = 100; y < 600; y += 60) {
    fill(100, y, 1000, y + 14, 0);
  }
  if (vertical) {
    fill(1050, 700, 1052, 1400, 190);
    fill(1050, 1000, 1052, 1002, 100);
  } else {
    fill(100, 1000, 1000, 1002, 190);
    fill(500, 1000, 502, 1002, 100);
  }
  return Raster(w, h, 3, bytes);
}

/// A 1131 x 1600 page of paper 240 with black bars, a gray 190 bar and, if [speck], a 2 x 2 speck of gray 100 12 pixels from it.
Raster _speckPage({required bool speck}) {
  const w = 1131;
  final bytes = Uint8List(w * 1600 * 3)..fillRange(0, w * 1600 * 3, 240);
  void fill(int x0, int y0, int x1, int y1, int v) {
    for (var y = y0; y < y1; y++) {
      bytes.fillRange((y * w + x0) * 3, (y * w + x1) * 3, v);
    }
  }

  for (var y = 100; y < 600; y += 60) {
    fill(100, y, 1000, y + 14, 0);
  }
  fill(514, 990, 516, 1010, 190);
  if (speck) fill(500, 1000, 502, 1002, 100);
  return Raster(w, 1600, 3, bytes);
}

/// A 1131 x 1600 page of paper 240 with black bars and a 2 x 2 speck at (500, 1000) whose gray rises from 100 to 215 over 3 pixels.
Raster _haloPage() {
  const w = 1131;
  final bytes = Uint8List(w * 1600 * 3)..fillRange(0, w * 1600 * 3, 240);
  void put(int x, int y, int v) =>
      bytes.fillRange((y * w + x) * 3, (y * w + x) * 3 + 3, v);
  for (var y = 100; y < 600; y += 60) {
    for (var x = 100; x < 1000; x++) {
      for (var d = 0; d < 14; d++) {
        put(x, y + d, 0);
      }
    }
  }
  const levels = [100, 150, 190, 215];
  for (var y = 996; y < 1006; y++) {
    for (var x = 496; x < 506; x++) {
      final d = math.max(
        math.max(500 - x, x - 501),
        math.max(1000 - y, y - 1001),
      );
      put(x, y, levels[math.max(0, d).clamp(0, 3)]);
    }
  }
  return Raster(w, 1600, 3, bytes);
}

/// Multiplies the pixels of [page] inside the box by [tone].
void _darken(Raster page, int x0, int y0, int x1, int y1, double tone) {
  for (var y = y0; y < y1; y++) {
    for (var x = x0; x < x1; x++) {
      for (var c = 0; c < 3; c++) {
        final k = (y * _w + x) * 3 + c;
        page.bytes[k] = (page.bytes[k] * tone).round();
      }
    }
  }
}

/// FNV-1a over [page]'s bytes.
int _checksum(Raster page) {
  var hash = 0x811c9dc5;
  for (final b in page.bytes) {
    hash = ((hash ^ b) * 0x01000193) & 0xffffffff;
  }
  return hash;
}
