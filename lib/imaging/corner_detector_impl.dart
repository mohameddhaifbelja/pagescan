import 'dart:io';
import 'dart:isolate';
import 'dart:math';
import 'dart:typed_data';

import 'package:image/image.dart' as img;

import '../core/corner_detector.dart';
import '../core/model/corners.dart';
import '../core/model/norm_point.dart';
import 'corner_geometry.dart';

/// Long side, in pixels, of the image the detector works on.
const workingLongSide = 320;

/// A page must cover at least this fraction of the frame.
const minAreaFraction = 0.15;

/// Minimum share of its convex hull the hole-filled region must cover.
const minSolidity = 0.9;

/// Minimum ratio of the quad's area to the region's hull area.
const minQuadFit = 0.9;

/// Interior angles outside this range are not a photographed page.
const minCornerAngleDeg = 45.0;
const maxCornerAngleDeg = 135.0;

/// A quad with more corners than this on the frame border is scenery cut off by the frame, such as a wall or desk.
const maxCornersOnFrame = 2;

/// Minimum share of outline points within [maxSideDistance] working pixels of a quad side; rounded or many-sided shapes fall short.
/// A page edge bowed outward by more than about 7% of its length, such as a curled book page or receipt, also falls short and returns null.
const minOnSideShare = 0.8;
const maxSideDistance = 3.0;

/// Minimum gap between the mean grey of the two Otsu classes, on a 0..255 scale.
const minContrast = 20.0;

/// The image at a path could not be read or decoded.
class CornerImageException implements Exception {
  const CornerImageException(this.path, this.reason);

  final String path;
  final String reason;

  @override
  String toString() => 'CornerImageException($path): $reason';
}

/// Finds the page quad with a pure-Dart threshold-and-hull pipeline, off the UI isolate.
class ImageCornerDetector implements CornerDetector {
  const ImageCornerDetector();

  @override
  Future<Corners?> detect(String imagePath) =>
      Isolate.run(() => _detectCornersInFile(imagePath));
}

/// Synchronous body of [ImageCornerDetector.detect].
Corners? _detectCornersInFile(String path) {
  final Uint8List bytes;
  try {
    bytes = File(path).readAsBytesSync();
  } on FileSystemException catch (e) {
    throw CornerImageException(path, e.message);
  }
  final img.Image? image;
  // Catch-all: on damaged bytes this one third-party decoder call also throws RangeError, TypeError and more.
  try {
    // The JPEG decoder bakes in the EXIF orientation itself.
    image = img.decodeJpg(bytes);
  } catch (e) {
    throw CornerImageException(path, '$e');
  }
  if (image == null) throw CornerImageException(path, 'not a decodable JPEG');
  return _detectCorners(_GreyImage.working(image));
}

/// A row-major 8-bit grey image.
class _GreyImage {
  _GreyImage(this.width, this.height, this.pixels);

  /// Downsamples to [workingLongSide] and blurs away fine texture and text.
  factory _GreyImage.working(img.Image image) {
    final wide = image.width >= image.height;
    final shrink = max(image.width, image.height) <= workingLongSide
        ? image
        : img.copyResize(
            image,
            width: wide ? workingLongSide : null,
            height: wide ? null : workingLongSide,
            interpolation: img.Interpolation.average,
          );
    final blurred = img.gaussianBlur(shrink, radius: 2);
    final pixels = Uint8List(blurred.width * blurred.height);
    for (var y = 0; y < blurred.height; y++) {
      for (var x = 0; x < blurred.width; x++) {
        pixels[y * blurred.width + x] = blurred
            .getPixel(x, y)
            .luminance
            .toInt();
      }
    }
    return _GreyImage(blurred.width, blurred.height, pixels);
  }

  final int width;
  final int height;
  final Uint8List pixels;
}

/// The page quad in [grey], normalized, or null when no confident page is found.
Corners? _detectCorners(_GreyImage grey) {
  final (:threshold, :gap) = _otsu(grey.pixels);
  if (gap < minContrast) return null;
  for (final bright in [true, false]) {
    final mask = Uint8List.fromList([
      for (final v in grey.pixels) (v > threshold) == bright ? 1 : 0,
    ]);
    final corners = _pageQuad(_largestRegion(mask, grey.width, grey.height));
    // shortcut: a white page on a lighter desk returns the desk outline and the user drags the corners; feature/detect-light-desk holds a refinement attempt that needs real photos to tune.
    if (corners != null) return corners;
  }
  return null;
}

/// Otsu's threshold (the dark class is <= threshold) and the gap between the class means.
({int threshold, double gap}) _otsu(Uint8List pixels) {
  final histogram = List<int>.filled(256, 0);
  for (final v in pixels) {
    histogram[v]++;
  }
  final total = pixels.length;
  var sumAll = 0.0;
  for (var i = 0; i < 256; i++) {
    sumAll += i * histogram[i];
  }
  var best = (threshold: 0, gap: 0.0);
  var bestVariance = -1.0;
  var countLo = 0;
  var sumLo = 0.0;
  for (var t = 0; t < 255; t++) {
    countLo += histogram[t];
    sumLo += t * histogram[t];
    final countHi = total - countLo;
    if (countLo == 0 || countHi == 0) continue;
    final gap = (sumAll - sumLo) / countHi - sumLo / countLo;
    final variance = countLo * countHi * gap * gap;
    if (variance > bestVariance) {
      bestVariance = variance;
      best = (threshold: t, gap: gap);
    }
  }
  return best;
}

/// A connected region, reduced to what the quad search needs.
typedef _Region = ({
  int width,
  int height,

  /// Area with enclosed holes (text, pictures) filled, in pixels.
  int filledArea,

  /// Outer pixel-edge points at each row's and column's extremes; dense along every side.
  List<Pt> outline,
});

_Region _largestRegion(Uint8List mask, int width, int height) {
  final labels = Int32List(mask.length);
  final queue = Int32List(mask.length);
  var bestLabel = 0;
  var bestCount = 0;
  var label = 0;
  for (var seed = 0; seed < mask.length; seed++) {
    if (mask[seed] == 0 || labels[seed] != 0) continue;
    label++;
    var head = 0;
    var tail = 0;
    queue[tail++] = seed;
    labels[seed] = label;
    while (head < tail) {
      final i = queue[head++];
      final x = i % width;
      for (final n in [
        if (x > 0) i - 1,
        if (x < width - 1) i + 1,
        if (i >= width) i - width,
        if (i + width < mask.length) i + width,
      ]) {
        if (mask[n] == 1 && labels[n] == 0) {
          labels[n] = label;
          queue[tail++] = n;
        }
      }
    }
    if (tail > bestCount) {
      bestCount = tail;
      bestLabel = label;
    }
  }
  final rows = <int, (int, int)>{};
  final columns = <int, (int, int)>{};
  for (var i = 0; bestLabel != 0 && i < labels.length; i++) {
    if (labels[i] != bestLabel) continue;
    final y = i ~/ width;
    final x = i % width;
    rows.update(y, (s) => (s.$1, x), ifAbsent: () => (x, x));
    columns.update(x, (s) => (s.$1, y), ifAbsent: () => (y, y));
  }
  return (
    width: width,
    height: height,
    filledArea: mask.length - _floodFromBorder(labels, bestLabel, width),
    outline: [
      for (final MapEntry(key: y, value: (x0, x1)) in rows.entries) ...[
        Pt(x0.toDouble(), y.toDouble()),
        Pt(x0.toDouble(), y + 1.0),
        Pt(x1 + 1.0, y.toDouble()),
        Pt(x1 + 1.0, y + 1.0),
      ],
      for (final MapEntry(key: x, value: (y0, y1)) in columns.entries) ...[
        Pt(x.toDouble(), y0.toDouble()),
        Pt(x + 1.0, y0.toDouble()),
        Pt(x.toDouble(), y1 + 1.0),
        Pt(x + 1.0, y1 + 1.0),
      ],
    ],
  );
}

/// Counts pixels outside region [label] reachable from the image border.
int _floodFromBorder(Int32List labels, int label, int width) {
  final seen = Uint8List(labels.length);
  final queue = Int32List(labels.length);
  var tail = 0;
  void visit(int i) {
    if (seen[i] == 1 || labels[i] == label) return;
    seen[i] = 1;
    queue[tail++] = i;
  }

  for (var i = 0; i < labels.length; i++) {
    final x = i % width;
    if (x == 0 || x == width - 1 || i < width || i >= labels.length - width) {
      visit(i);
    }
  }
  for (var head = 0; head < tail; head++) {
    final i = queue[head];
    final x = i % width;
    if (x > 0) visit(i - 1);
    if (x < width - 1) visit(i + 1);
    if (i >= width) visit(i - width);
    if (i + width < labels.length) visit(i + width);
  }
  return tail;
}

Corners? _pageQuad(_Region region) {
  final hull = convexHull(region.outline);
  final rough = reduceToQuad(hull);
  if (rough == null) return null;
  final quad = refineQuad(rough, region.outline);
  if (quad == null) return null;
  final onFrame = quad.where(
    (p) =>
        p.x <= 1 ||
        p.y <= 1 ||
        p.x >= region.width - 1 ||
        p.y >= region.height - 1,
  );
  if (onFrame.length > maxCornersOnFrame) return null;
  final frame = (region.width * region.height).toDouble();
  final area = polygonArea(quad);
  if (area < minAreaFraction * frame) return null;
  final hullArea = polygonArea(hull);
  if (region.filledArea / hullArea < minSolidity ||
      area / hullArea < minQuadFit) {
    return null;
  }
  final angles = cornerAnglesDeg(quad);
  if (angles.any((a) => a < minCornerAngleDeg || a > maxCornerAngleDeg)) {
    return null;
  }
  if (_onSideShare(region.outline, quad) < minOnSideShare) return null;
  return Corners.fromUnordered([
    for (final p in quad)
      NormPoint(
        (p.x / region.width).clamp(0.0, 1.0),
        (p.y / region.height).clamp(0.0, 1.0),
      ),
  ]);
}

/// Share of [points] within [maxSideDistance] of the line through a side of [quad].
double _onSideShare(List<Pt> points, List<Pt> quad) {
  bool nearSide(Pt p) => [
    for (var i = 0; i < 4; i++) (quad[i], quad[(i + 1) % 4]),
  ].any((side) => _lineDistance(p, side.$1, side.$2) <= maxSideDistance);
  return points.where(nearSide).length / points.length;
}

double _lineDistance(Pt p, Pt a, Pt b) {
  final d = b - a;
  return ((p.x - a.x) * d.y - (p.y - a.y) * d.x).abs() / d.magnitude;
}
