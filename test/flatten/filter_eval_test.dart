import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:pagescan/imaging/raster.dart';

import '../../tool/filter_eval.dart';

/// A [w] x [h] gray page of [paper] with [dark] pixels set to 0.
Raster _page(int w, int h, {int paper = 255, bool Function(int, int)? dark}) {
  final bytes = Uint8List(w * h);
  for (var y = 0; y < h; y++) {
    for (var x = 0; x < w; x++) {
      bytes[y * w + x] = (dark?.call(x, y) ?? false) ? 0 : paper;
    }
  }
  return Raster(w, h, 1, bytes);
}

void main() {
  test('paper brightness is the median of the brightest half', () {
    expect(measure(_page(100, 100, paper: 200)).paper, 200);
    final halfInk = _page(100, 100, paper: 240, dark: (x, y) => x < 50);
    expect(measure(halfInk).paper, 240);
  });

  test(
    'paper evenness is near zero on even paper and large under a shadow',
    () {
      expect(measure(_page(160, 160, paper: 230)).evenness, 0);
      final bytes = Uint8List(160 * 160);
      for (var i = 0; i < bytes.length; i++) {
        bytes[i] = i % 160 < 80 ? 250 : 150;
      }
      expect(measure(Raster(160, 160, 1, bytes)).evenness, 100);
    },
  );

  test('specks count small isolated dark blobs per megapixel only', () {
    bool dot(int x, int y, int cx, int cy) =>
        x >= cx && x < cx + 2 && y >= cy && y < cy + 2;
    final specks = _page(
      1000,
      1000,
      dark: (x, y) => dot(x, y, 100, 100) || dot(x, y, 500, 500),
    );
    expect(measure(specks).specks, 2);
    final dotBesideStroke = _page(
      1000,
      1000,
      dark: (x, y) =>
          dot(x, y, 100, 100) || (x >= 104 && x < 110 && y >= 90 && y < 140),
    );
    expect(measure(dotBesideStroke).specks, 0);
  });

  test(
    'midtones are the share of pixels neither near-white nor near-black',
    () {
      expect(measure(_page(100, 100, dark: (x, y) => x < 30)).midtones, 0);
      final bytes = Uint8List(100 * 100)..fillRange(0, 2500, 128);
      bytes.fillRange(2500, 10000, 255);
      expect(measure(Raster(100, 100, 1, bytes)).midtones, 0.25);
    },
  );

  test('a sheet sets pages side by side in RGB at the tallest height', () {
    final sheet = sideBySide([Raster(4, 3, 3, Uint8List(36)), _page(2, 2)]);
    expect((sheet.width, sheet.height, sheet.channels), (4 + 2 + gap, 3, 3));
    expect(sheet.bytes[0], 0, reason: 'first page');
    expect(sheet.bytes[4 * 3], 255, reason: 'white gap');
    expect(sheet.bytes[(2 * sheet.width + 4 + gap) * 3], 255, reason: 'below');
  });
}
