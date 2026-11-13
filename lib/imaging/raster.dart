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

/// Bradley-Roth adaptive threshold: a pixel is ink when it is [darkness] below its local mean.
///
/// The local mean over a window about 1/8 of the page wide follows shadows and uneven light.
Raster binarize(Raster gray, {double darkness = 0.15}) {
  final w = gray.width;
  final h = gray.height;
  final r = (w > h ? w : h) ~/ 16 + 1;
  final sums = _integral(gray);
  final out = Uint8List(w * h);
  for (var y = 0; y < h; y++) {
    final ya = y - r < 0 ? 0 : y - r;
    final yb = y + r + 1 > h ? h : y + r + 1;
    for (var x = 0; x < w; x++) {
      final xa = x - r < 0 ? 0 : x - r;
      final xb = x + r + 1 > w ? w : x + r + 1;
      final area = (xb - xa) * (yb - ya);
      final sum =
          sums[yb * (w + 1) + xb] -
          sums[ya * (w + 1) + xb] -
          sums[yb * (w + 1) + xa] +
          sums[ya * (w + 1) + xa];
      final v = gray.bytes[y * w + x];
      out[y * w + x] = v * area <= sum * (1 - darkness) ? 0 : 255;
    }
  }
  return Raster(w, h, 1, out);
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
