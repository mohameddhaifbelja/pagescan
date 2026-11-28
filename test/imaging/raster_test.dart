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
}
