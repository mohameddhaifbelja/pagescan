import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:pagescan/core/page_detector.dart';

LumaFrame frame(int bytes, int width, int height) => LumaFrame(
  bytes: Uint8List(bytes),
  width: width,
  height: height,
  rowStride: 4,
);

void main() {
  test('LumaFrame needs a buffer that holds every row', () {
    expect(frame(11, 3, 3).height, 3);
    expect(() => frame(10, 3, 3), throwsArgumentError);
    expect(() => frame(12, 5, 2), throwsArgumentError);
  });

  test('UnreadableImageException names the photo it could not read', () {
    expect(UnreadableImageException('/a.jpg').path, '/a.jpg');
  });
}
