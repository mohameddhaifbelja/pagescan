import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:pagescan/imaging/homography.dart';
import 'package:pagescan/imaging/raster.dart';

void main() {
  test('grayscale uses luma weights and yields one channel', () {
    final rgb = Raster(2, 1, 3, Uint8List.fromList([255, 0, 0, 255, 255, 255]));
    final gray = toGrayscale(rgb);
    expect(gray.channels, 1);
    expect(gray.bytes[0], closeTo(76, 1));
    expect(gray.bytes[1], 255);
  });

  test('warp samples bilinearly between source pixels', () {
    final src = Raster(2, 1, 1, Uint8List.fromList([0, 200]));
    // Identity in edge coordinates; output pixel centres fall on 0.25 and 0.75 of the span.
    final h = Homography.between(
      const [(0.0, 0.0), (4.0, 0.0), (4.0, 1.0), (0.0, 1.0)],
      const [(0.0, 0.0), (2.0, 0.0), (2.0, 1.0), (0.0, 1.0)],
    );
    final out = warpPerspective(src, h, 4, 1);
    expect(out.bytes, [0, 50, 150, 200]);
  });

  test('binarize keeps text black and paper white under a shadow gradient', () {
    const w = 400;
    const h = 200;
    final bytes = Uint8List(w * h);
    for (var y = 0; y < h; y++) {
      for (var x = 0; x < w; x++) {
        final paper = 250 - 170 * x / w;
        final ink = y % 20 < 4 && x % 10 < 6;
        bytes[y * w + x] = (ink ? paper * 0.35 : paper).round();
      }
    }
    final bw = binarize(Raster(w, h, 1, bytes));
    int at(int x, int y) => bw.bytes[y * w + x];
    expect(at(5, 10), 255, reason: 'bright paper');
    expect(at(395, 10), 255, reason: 'shadowed paper');
    expect(at(2, 1), 0, reason: 'bright ink');
    expect(at(392, 1), 0, reason: 'shadowed ink');
    expect(bw.bytes.every((v) => v == 0 || v == 255), isTrue);
  });
}
