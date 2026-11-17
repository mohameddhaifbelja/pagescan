import 'dart:math' as math;
import 'dart:typed_data';

import 'homography.dart';

/// An 8-bit image with interleaved channels (1 = gray, 3 = RGB), row-major.
final class Raster {
  Raster(this.width, this.height, this.channels, this.bytes)
    : assert(bytes.length == width * height * channels);

  final int width;
  final int height;
  final int channels;
  final Uint8List bytes;
}

/// Renders a [width] x [height] raster whose pixel centres [toSource] maps into [src].
///
/// [toSource] works in edge coordinates: pixel (i, j) spans [i, i+1] x [j, j+1].
Raster warpPerspective(Raster src, Homography toSource, int width, int height) {
  final ch = src.channels;
  final out = Uint8List(width * height * ch);
  final s = src.bytes;
  final maxX = src.width - 1;
  final maxY = src.height - 1;
  var o = 0;
  for (var j = 0; j < height; j++) {
    for (var i = 0; i < width; i++) {
      final (ex, ey) = toSource.apply(i + 0.5, j + 0.5);
      final x = (ex - 0.5).clamp(0.0, maxX.toDouble());
      final y = (ey - 0.5).clamp(0.0, maxY.toDouble());
      final x0 = x.floor();
      final y0 = y.floor();
      final x1 = x0 < maxX ? x0 + 1 : x0;
      final y1 = y0 < maxY ? y0 + 1 : y0;
      final fx = x - x0;
      final fy = y - y0;
      final r0 = y0 * src.width;
      final r1 = y1 * src.width;
      for (var c = 0; c < ch; c++) {
        final top =
            s[(r0 + x0) * ch + c] * (1 - fx) + s[(r0 + x1) * ch + c] * fx;
        final bot =
            s[(r1 + x0) * ch + c] * (1 - fx) + s[(r1 + x1) * ch + c] * fx;
        out[o++] = (top * (1 - fy) + bot * fy).round();
      }
    }
  }
  return Raster(width, height, ch, out);
}

/// Converts RGB to one luma channel (BT.601 weights).
Raster toGrayscale(Raster rgb) {
  final n = rgb.width * rgb.height;
  final out = Uint8List(n);
  final s = rgb.bytes;
  for (var i = 0, k = 0; i < n; i++, k += 3) {
    out[i] = (77 * s[k] + 150 * s[k + 1] + 29 * s[k + 2] + 128) >> 8;
  }
  return Raster(rgb.width, rgb.height, 1, out);
}

/// Blobs below [dark] that fit a 1/400-of-the-page square with nothing else below [dark] within 1/100 of the page, and, if [near] is given, whose ink below [near] ends within [reach] pixels, as pixel indices.
List<List<int>> isolatedSpecks(
  Raster gray,
  int dark, {
  int? near,
  int reach = 8,
}) {
  final w = gray.width;
  final h = gray.height;
  final long = math.max(w, h);
  final maxArea = math.pow(math.max(2, long ~/ 400), 2);
  final margin = math.max(2, long ~/ 100);
  final mask = Uint8List(w * h);
  for (var i = 0; i < mask.length; i++) {
    if (gray.bytes[i] < dark) mask[i] = 1;
  }
  final darkSums = _integral(Raster(w, h, 1, mask));
  double countIn(int x0, int y0, int x1, int y1) {
    final (a, b) = (math.max(0, x0), math.max(0, y0));
    final (c, d) = (math.min(w, x1), math.min(h, y1));
    return darkSums[d * (w + 1) + c] -
        darkSums[b * (w + 1) + c] -
        darkSums[d * (w + 1) + a] +
        darkSums[b * (w + 1) + a];
  }

  final specks = <List<int>>[];
  for (var start = 0; start < mask.length; start++) {
    if (mask[start] != 1) continue;
    mask[start] = 2;
    final blob = [start];
    var (x0, y0, x1, y1) = (w, h, 0, 0);
    for (var k = 0; k < blob.length; k++) {
      final (x, y) = (blob[k] % w, blob[k] ~/ w);
      (x0, y0) = (math.min(x0, x), math.min(y0, y));
      (x1, y1) = (math.max(x1, x), math.max(y1, y));
      for (var ny = math.max(0, y - 1); ny <= math.min(h - 1, y + 1); ny++) {
        for (var nx = math.max(0, x - 1); nx <= math.min(w - 1, x + 1); nx++) {
          if (mask[ny * w + nx] != 1) continue;
          mask[ny * w + nx] = 2;
          blob.add(ny * w + nx);
        }
      }
    }
    if (blob.length <= maxArea &&
        countIn(x0 - margin, y0 - margin, x1 + 1 + margin, y1 + 1 + margin) ==
            blob.length &&
        (near == null ||
            near <= dark ||
            !_inkLeaves(gray, blob, (x0, y0, x1, y1), near, reach))) {
      specks.add(blob);
    }
  }
  return specks;
}

/// Whether ink below [near] connected to [blob] reaches the edge of its box [box] grown by [reach], unless that edge is the page edge.
bool _inkLeaves(
  Raster gray,
  List<int> blob,
  (int, int, int, int) box,
  int near,
  int reach,
) {
  final (w, h) = (gray.width, gray.height);
  final (x0, y0, x1, y1) = box;
  final (ax, ay) = (math.max(0, x0 - reach), math.max(0, y0 - reach));
  final (bx, by) = (math.min(w - 1, x1 + reach), math.min(h - 1, y1 + reach));
  final (openL, openT) = (x0 - reach > 0, y0 - reach > 0);
  final (openR, openB) = (x1 + reach < w - 1, y1 + reach < h - 1);
  final bw = bx - ax + 1;
  final seen = Uint8List(bw * (by - ay + 1));
  final queue = <int>[];
  for (final i in blob) {
    final j = (i ~/ w - ay) * bw + i % w - ax;
    seen[j] = 1;
    queue.add(i);
  }
  for (var k = 0; k < queue.length; k++) {
    final (x, y) = (queue[k] % w, queue[k] ~/ w);
    if ((openL && x == ax) ||
        (openR && x == bx) ||
        (openT && y == ay) ||
        (openB && y == by)) {
      return true;
    }
    for (var ny = math.max(ay, y - 1); ny <= math.min(by, y + 1); ny++) {
      for (var nx = math.max(ax, x - 1); nx <= math.min(bx, x + 1); nx++) {
        final j = (ny - ay) * bw + nx - ax;
        if (seen[j] == 1 || gray.bytes[ny * w + nx] >= near) continue;
        seen[j] = 1;
        queue.add(ny * w + nx);
      }
    }
  }
  return false;
}

/// The mean of [gray] over the (2 * [radius] + 1)-pixel square around each pixel, clipped at the edges.
Float64List boxMean(Raster gray, int radius) {
  final w = gray.width;
  final h = gray.height;
  final sums = _integral(gray);
  final out = Float64List(w * h);
  for (var y = 0; y < h; y++) {
    final ya = math.max(0, y - radius);
    final yb = math.min(h, y + radius + 1);
    for (var x = 0; x < w; x++) {
      final xa = math.max(0, x - radius);
      final xb = math.min(w, x + radius + 1);
      out[y * w + x] =
          (sums[yb * (w + 1) + xb] -
              sums[ya * (w + 1) + xb] -
              sums[yb * (w + 1) + xa] +
              sums[ya * (w + 1) + xa]) /
          ((xb - xa) * (yb - ya));
    }
  }
  return out;
}

/// Summed-area table with a zero first row and column, (w+1) x (h+1).
Float64List _integral(Raster gray) {
  final w = gray.width;
  final sums = Float64List((w + 1) * (gray.height + 1));
  for (var y = 0; y < gray.height; y++) {
    var row = 0.0;
    for (var x = 0; x < w; x++) {
      row += gray.bytes[y * w + x];
      sums[(y + 1) * (w + 1) + x + 1] = sums[y * (w + 1) + x + 1] + row;
    }
  }
  return sums;
}
