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

/// True for a JPEG with no end marker FF D9 after its scan starts: the decoder would return a half-grey image.
///
/// Data after the image (a Motion Photo video, a gain map, a SEF trailer) is allowed; markers before the scan, such as an EXIF thumbnail's, do not count.
bool _isTruncatedJpeg(String path) {
  final file = File(path);
  if (!file.existsSync()) return false;
  final bytes = file.readAsBytesSync();
  if (bytes.length < 4 || bytes[0] != 0xFF || bytes[1] != 0xD8) return false;
  final scan = _scanStart(bytes);
  if (scan == null) return true;
  for (var i = scan; i + 1 < bytes.length; i++) {
    if (bytes[i] == 0xFF && bytes[i + 1] == 0xD9) return false;
  }
  return true;
}

/// Offset of the first start-of-scan marker, skipping each segment before it by its length; null when the file ends first.
int? _scanStart(Uint8List bytes) {
  var pos = 2;
  while (pos + 3 < bytes.length) {
    if (bytes[pos] != 0xFF) {
      // Stray bytes between segments: the decoder skips to the next marker, so do we.
      pos = bytes.indexOf(0xFF, pos);
      if (pos < 0) return null;
      continue;
    }
    final marker = bytes[pos + 1];
    if (marker == 0xFF) {
      pos++;
    } else if (marker == 0xDA) {
      return pos;
    } else if (marker == 0x01 || (marker >= 0xD0 && marker <= 0xD7)) {
      pos += 2;
    } else {
      pos += 2 + (bytes[pos + 2] << 8 | bytes[pos + 3]);
    }
  }
  return null;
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
      // dartcv4 2.2.2 `new`s this wrapper and never frees it. Remove this free when dartcv4 moves: 2.3 frees it by finalizer.
      malloc.free(contour.ptr);
    }
  }
  return out;
}
