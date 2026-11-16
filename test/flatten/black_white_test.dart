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

/// A page lit from the left (paper 240 falling to 140) with dark text, a light-grey stroke and one speck.
Raster _page() {
  final bytes = Uint8List(_w * _h * 3);
  for (var y = 0; y < _h; y++) {
    for (var x = 0; x < _w; x++) {
      final paper = 240 - 100 * x / _w;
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

/// FNV-1a over [page]'s bytes.
int _checksum(Raster page) {
  var hash = 0x811c9dc5;
  for (final b in page.bytes) {
    hash = ((hash ^ b) * 0x01000193) & 0xffffffff;
  }
  return hash;
}
