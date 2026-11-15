import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:pagescan/core/page_detector.dart';
import 'package:pagescan/ui/camera/small_frame.dart';

/// A frame whose pixel at (x, y) is [value] and whose row padding is 255.
LumaFrame frameOf(
  int width,
  int height,
  int Function(int x, int y) value, {
  int padding = 0,
}) {
  final stride = width + padding;
  final bytes = Uint8List(stride * height)..fillRange(0, stride * height, 255);
  for (var y = 0; y < height; y++) {
    for (var x = 0; x < width; x++) {
      bytes[y * stride + x] = value(x, y);
    }
  }
  return LumaFrame(
    bytes: bytes,
    width: width,
    height: height,
    rowStride: stride,
  );
}

void main() {
  test('a frame already within the detect size is handed over as it is', () {
    final frame = frameOf(detectSide, 360, (x, y) => x % 7, padding: 16);

    expect(shrinkForDetection(frame), same(frame));
  });

  test('one pixel over the detect size halves the frame', () {
    final small = shrinkForDetection(frameOf(detectSide + 1, 10, (x, y) => 9));

    expect((small.width, small.height, small.rowStride), (240, 5, 240));
    expect(small.bytes.every((b) => b == 9), isTrue);
  });

  test('a portrait frame shrinks by its height', () {
    final small = shrinkForDetection(frameOf(300, 1440, (x, y) => 0));

    expect((small.width, small.height), (100, 480));
  });

  test('rows and columns left over from the last whole block are dropped', () {
    final small = shrinkForDetection(
      frameOf(962, 5, (x, y) => x >= 960 || y >= 4 ? 200 : 10, padding: 3),
    );

    expect((small.width, small.height), (320, 1));
    expect(small.bytes.every((b) => b == 10), isTrue);
  });

  test('each pixel is the rounded-down mean of its block', () {
    final small = shrinkForDetection(
      frameOf(964, 3, (x, y) => x.isEven ? 1 : 2),
    );

    expect(small.bytes.length, 321);
    expect(small.bytes.take(2), [1, 1]);
  });
}
