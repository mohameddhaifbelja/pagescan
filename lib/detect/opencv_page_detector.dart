import 'dart:isolate';
import 'dart:math';
import 'dart:typed_data';

import 'package:opencv_dart/opencv_dart.dart' as cv;

import '../core/model/page_outline.dart';
import '../core/page_detector.dart';
import '../core/model/corners.dart';
import '../core/model/norm_point.dart';
import 'cv_trace.dart';
import 'page_fit.dart';
import 'page_lines.dart';
import 'quad_search.dart';

export '../core/page_detector.dart' show UnreadableImageException;

/// Photos and frames are shrunk to this longest side before lines are searched for.
const _workingSide = 512;

/// Live frames are shrunk by an integer factor until their longest side is at most this before contours are traced.
const _maxFrameSide = 480;

/// Finds the page as a traced contour, else among quads of line segments, scored in pure Dart; every call runs on a background isolate.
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
  final color = readColor(path);
  if (color == null) throw UnreadableImageException(path);
  final gray = cv.cvtColor(color, cv.COLOR_BGR2GRAY);
  try {
    return _traced(gray) ?? _lined(color);
  } finally {
    gray.dispose();
    color.dispose();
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
  final traced = grayFromLuma(
    small.bytes,
    small.width,
    small.height,
    small.stride,
  );
  try {
    return _traced(traced) ?? _linedLuma(bytes, width, height, stride);
  } finally {
    traced.dispose();
  }
}

/// The page among quads of line segments in a luma frame, shrunk to the working size before it becomes colour.
PageOutline? _linedLuma(Uint8List bytes, int width, int height, int stride) {
  final gray = grayFromLuma(bytes, width, height, stride);
  try {
    final scale = _workingSide / max(width, height);
    final small = scale < 1
        ? cv.resize(gray, (
            (width * scale).round(),
            (height * scale).round(),
          ), interpolation: cv.INTER_AREA)
        : gray.clone();
    try {
      final color = cv.cvtColor(small, cv.COLOR_GRAY2BGR);
      try {
        return _lined(color);
      } finally {
        color.dispose();
      }
    } finally {
      small.dispose();
    }
  } finally {
    gray.dispose();
  }
}

/// The page as the best boundary traced around Canny edges; null when none looks like one.
PageOutline? _traced(cv.Mat gray) {
  final trace = traceGray(gray);
  return bestPageFit(
    trace.boundaries,
    trace.edges,
    trace.gray,
  )?.toOutline(gray.cols, gray.rows);
}

/// The page among quads of line segments in a colour image at the working size.
PageOutline? _lined(cv.Mat color) {
  final scale = _workingSide / max(color.rows, color.cols);
  final small = scale < 1
      ? cv.resize(color, (
          (color.cols * scale).round(),
          (color.rows * scale).round(),
        ), interpolation: cv.INTER_AREA)
      : color.clone();
  final gray = cv.cvtColor(small, cv.COLOR_BGR2GRAY);
  final blurred = cv.medianBlur(small, 5);
  final lab = cv.cvtColor(blurred, cv.COLOR_BGR2Lab);
  try {
    final evidence = SideEvidence(
      Uint8List.fromList(lab.data),
      lab.cols,
      lab.rows,
      3,
    );
    final quad = bestQuad(findLines(gray), evidence);
    if (quad == null) return null;
    final [tl, tr, br, bl] = [
      for (final p in quad)
        NormPoint(p.x / (lab.cols - 1), p.y / (lab.rows - 1)),
    ];
    return PageOutline(
      Corners(topLeft: tl, topRight: tr, bottomRight: br, bottomLeft: bl),
    );
  } finally {
    for (final m in [small, gray, blurred, lab]) {
      m.dispose();
    }
  }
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
