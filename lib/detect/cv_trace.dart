import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:ffi/ffi.dart';
import 'package:opencv_dart/opencv_dart.dart' as cv;

import 'page_fit.dart';
import 'polygon.dart';

/// Canny threshold pairs; each finds a different set of edges and all of them propose boundaries.
const _cannyThresholds = [(20.0, 60.0), (50.0, 150.0)];

/// A traced boundary shorter than this share of sqrt(width * height) cannot surround a page.
const _minBoundaryShare = 1.0;

/// Below this longest side a photo is read at full size; above, at the largest reduction that keeps it.
const _minWorkingSide = 640;

/// The edges and boundaries one OpenCV pass finds in a grayscale image, and a copy of its pixels.
typedef Trace = ({List<List<Pt>> boundaries, EdgeMap edges, Uint8List gray});

/// Reads the photo at [path] as grayscale, upright per its EXIF tag, shrunk by the JPEG decoder; null when unreadable or a cut-short JPEG.
cv.Mat? readGray(String path) {
  if (_isTruncatedJpeg(path)) return null;
  for (final flags in [
    cv.IMREAD_REDUCED_GRAYSCALE_4,
    cv.IMREAD_REDUCED_GRAYSCALE_2,
    cv.IMREAD_GRAYSCALE,
  ]) {
    final gray = cv.imread(path, flags: flags);
    if (gray.isEmpty) {
      gray.dispose();
      return null;
    }
    if (max(gray.rows, gray.cols) >= _minWorkingSide ||
        flags == cv.IMREAD_GRAYSCALE) {
      return gray;
    }
    gray.dispose();
  }
  throw StateError('unreachable');
}

/// Bytes read from the end of a JPEG to find its end marker past any zero padding.
const _jpegTailBytes = 64 * 1024;

/// True for a JPEG whose last non-zero bytes are not the end marker FF D9: the decoder would return a half-grey image.
bool _isTruncatedJpeg(String path) {
  final file = File(path);
  if (!file.existsSync()) return false;
  final raf = file.openSync();
  try {
    final length = raf.lengthSync();
    if (length < 4) return false;
    if (raf.readSync(2) case [0xFF, 0xD8]) {
      final start = max(2, length - _jpegTailBytes);
      raf.setPositionSync(start);
      final tail = raf.readSync(length - start);
      var end = tail.length;
      while (end > 0 && tail[end - 1] == 0) {
        end--;
      }
      return end < 2 || tail[end - 2] != 0xFF || tail[end - 1] != 0xD9;
    }
    return false;
  } finally {
    raf.closeSync();
  }
}

/// Copies [height] rows of [width] luma bytes, [rowStride] apart, into a grayscale Mat.
cv.Mat grayFromLuma(Uint8List bytes, int width, int height, int rowStride) {
  final gray = cv.Mat.zeros(height, width, cv.MatType.CV_8UC1);
  final data = gray.data;
  for (var y = 0; y < height; y++) {
    data.setRange(y * width, (y + 1) * width, bytes, y * rowStride);
  }
  return gray;
}

/// Finds edges in [gray] and traces the boundaries they enclose.
Trace traceGray(cv.Mat gray) {
  final (width, height) = (gray.cols, gray.rows);
  final union = Uint8List(width * height);
  final boundaries = <List<Pt>>[];
  final smooth = cv.medianBlur(gray, 5);
  final kernel = cv.Mat.ones(3, 3, cv.MatType.CV_8UC1);
  try {
    for (final (low, high) in _cannyThresholds) {
      final edges = cv.canny(smooth, low, high);
      cv.Mat? closed;
      cv.Contours? contours;
      cv.VecVec4i? hierarchy;
      try {
        closed = _dilate(edges, kernel);
        (contours, hierarchy) = cv.findContours(
          closed,
          cv.RETR_LIST,
          cv.CHAIN_APPROX_NONE,
        );
        final data = edges.data;
        for (var i = 0; i < union.length; i++) {
          union[i] |= data[i];
        }
        boundaries.addAll(_points(contours, sqrt(width * height)));
      } finally {
        edges.dispose();
        closed?.dispose();
        contours?.dispose();
        hierarchy?.dispose();
      }
    }
  } finally {
    smooth.dispose();
    kernel.dispose();
  }
  return (
    boundaries: boundaries,
    edges: EdgeMap(union, width, height),
    gray: Uint8List.fromList(gray.data),
  );
}

/// Dilates by [kernel], holding the anchor and border value until the native call is done (opencv_dart issue #464).
cv.Mat _dilate(cv.Mat src, cv.Mat kernel) {
  final anchor = cv.Point(-1, -1);
  final border = cv.Scalar();
  final out = cv.dilate(src, kernel, anchor: anchor, borderValue: border);
  anchor.dispose();
  border.dispose();
  return out;
}

/// Copies every contour long enough to surround a page out of native memory.
List<List<Pt>> _points(cv.Contours contours, double scale) {
  final out = <List<Pt>>[];
  for (var i = 0; i < contours.length; i++) {
    final contour = contours[i];
    try {
      final n = contour.length;
      if (n < _minBoundaryShare * scale) continue;
      final mat = cv.Mat.fromVec(contour);
      final bytes = mat.data;
      final xy = bytes.buffer.asInt32List(bytes.offsetInBytes, 2 * n);
      out.add([
        for (var k = 0; k < n; k++) Pt(xy[2 * k] * 1.0, xy[2 * k + 1] * 1.0),
      ]);
      mat.dispose();
    } finally {
      // dartcv4 2.2.2 `new`s this wrapper and never frees it; it holds one pointer, so free() releases it. Drop once upstream frees it.
      malloc.free(contour.ptr);
    }
  }
  return out;
}
