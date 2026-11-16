import 'dart:isolate';
import 'dart:math';
import 'dart:typed_data';

import 'package:opencv_dart/opencv_dart.dart' as cv;

import '../core/model/page_outline.dart';
import '../core/page_detector.dart';
import 'cv_trace.dart';
import 'page_fit.dart';

export '../core/page_detector.dart' show UnreadableImageException;

/// Live frames are shrunk by an integer factor until their longest side is at most this.
const _maxFrameSide = 480;

/// Finds the page with OpenCV edges and contours, scored in pure Dart; every call runs on a background isolate.
class OpenCvPageDetector implements PageDetector {
  const OpenCvPageDetector();

  @override
  Future<PageOutline?> detect(String imagePath) =>
      Isolate.run(() => detectPhotoSync(imagePath));

  @override
  Future<PageOutline?> detectFrame(LumaFrame frame) {
    final (width, height, stride) = (
      frame.width,
      frame.height,
      frame.rowStride,
    );
    final plane = TransferableTypedData.fromList([frame.bytes]);
    return Isolate.run(
      () => detectLumaSync(
        plane.materialize().asUint8List(),
        width,
        height,
        stride,
      ),
    );
  }
}

/// Finds the page in the photo at [path] on the calling isolate.
PageOutline? detectPhotoSync(String path) {
  final gray = readGray(path);
  if (gray == null) throw UnreadableImageException(path);
  try {
    return _outline(gray);
  } finally {
    gray.dispose();
  }
}

/// Finds the page in a luma frame on the calling isolate.
PageOutline? detectLumaSync(
  Uint8List bytes,
  int width,
  int height,
  int stride,
) {
  final factor = (max(width, height) / _maxFrameSide).ceil();
  final small = factor == 1
      ? (bytes: bytes, width: width, height: height, stride: stride)
      : _shrink(bytes, width, height, stride, factor);
  final gray = grayFromLuma(
    small.bytes,
    small.width,
    small.height,
    small.stride,
  );
  try {
    return _outline(gray);
  } finally {
    gray.dispose();
  }
}

PageOutline? _outline(cv.Mat gray) {
  final trace = traceGray(gray);
  return bestPageFit(
    trace.boundaries,
    trace.edges,
    trace.gray,
  )?.toOutline(gray.cols, gray.rows);
}

/// Averages [factor] by [factor] blocks of a strided luma plane into a tight one.
({Uint8List bytes, int width, int height, int stride}) _shrink(
  Uint8List bytes,
  int width,
  int height,
  int stride,
  int factor,
) {
  final (w, h) = (width ~/ factor, height ~/ factor);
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
  return (bytes: out, width: w, height: h, stride: w);
}
