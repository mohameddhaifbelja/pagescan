import 'dart:math';
import 'dart:typed_data';

import '../../core/page_detector.dart';

/// Longest side of a frame handed to the detector, the size it shrinks to itself, so detection is unchanged.
const detectSide = 480;

/// [frame] shrunk by the smallest integer factor that fits [detectSide], each pixel the mean of its block.
LumaFrame shrinkForDetection(LumaFrame frame) {
  final factor = (max(frame.width, frame.height) / detectSide).ceil();
  if (factor == 1) return frame;
  final (bytes, stride) = (frame.bytes, frame.rowStride);
  final (w, h) = (frame.width ~/ factor, frame.height ~/ factor);
  final out = Uint8List(w * h);
  final area = factor * factor;
  for (var y = 0; y < h; y++) {
    for (var x = 0; x < w; x++) {
      var sum = 0;
      for (var dy = 0; dy < factor; dy++) {
        final row = (y * factor + dy) * stride + x * factor;
        for (var dx = 0; dx < factor; dx++) {
          sum += bytes[row + dx];
        }
      }
      out[y * w + x] = sum ~/ area;
    }
  }
  return LumaFrame(bytes: out, width: w, height: h, rowStride: w);
}
