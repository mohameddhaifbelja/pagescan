import 'dart:math' as math;
import 'dart:typed_data';

import '../core/model/scan_filter.dart';
import '../imaging/raster.dart';
import 'black_white.dart';

/// The page as shown and exported: shrunk to fit [maxDimension] if given, filtered, then turned clockwise.
Raster renderPage(
  Raster flat,
  ScanFilter filter,
  int quarterTurns, {
  int? maxDimension,
}) {
  final small = maxDimension == null ? flat : shrinkToFit(flat, maxDimension);
  final filtered = switch (filter) {
    ScanFilter.original => small,
    ScanFilter.enhance => enhance(small),
    ScanFilter.grayscale => toGrayscale(small),
    ScanFilter.blackWhite => blackWhite(small),
  };
  return rotateClockwise(filtered, quarterTurns);
}

/// Area-averages [src] down so neither side exceeds [maxDimension]; never enlarges.
Raster shrinkToFit(Raster src, int maxDimension) {
  if (maxDimension < 1) {
    throw ArgumentError.value(maxDimension, 'maxDimension', 'must be >= 1');
  }
  final scale = maxDimension / math.max(src.width, src.height);
  if (scale >= 1) return src;
  return _boxResize(
    src,
    math.max(1, (src.width * scale).round()),
    math.max(1, (src.height * scale).round()),
  );
}

Raster _boxResize(Raster src, int width, int height) {
  final ch = src.channels;
  final out = Uint8List(width * height * ch);
  final sums = List<int>.filled(ch, 0);
  for (var j = 0; j < height; j++) {
    final y0 = j * src.height ~/ height;
    final y1 = math.max(y0 + 1, (j + 1) * src.height ~/ height);
    for (var i = 0; i < width; i++) {
      final x0 = i * src.width ~/ width;
      final x1 = math.max(x0 + 1, (i + 1) * src.width ~/ width);
      sums.fillRange(0, ch, 0);
      for (var y = y0; y < y1; y++) {
        for (
          var k = (y * src.width + x0) * ch;
          k < (y * src.width + x1) * ch;
          k += ch
        ) {
          for (var c = 0; c < ch; c++) {
            sums[c] += src.bytes[k + c];
          }
        }
      }
      final n = (x1 - x0) * (y1 - y0);
      for (var c = 0; c < ch; c++) {
        out[(j * width + i) * ch + c] = (sums[c] + n ~/ 2) ~/ n;
      }
    }
  }
  return Raster(width, height, ch, out);
}

/// Turns [src] by [quarterTurns] (0..3) steps of 90 degrees clockwise.
Raster rotateClockwise(Raster src, int quarterTurns) {
  RangeError.checkValueInInterval(quarterTurns, 0, 3, 'quarterTurns');
  if (quarterTurns == 0) return src;
  final w = src.width;
  final h = src.height;
  final ch = src.channels;
  final odd = quarterTurns.isOdd;
  final ow = odd ? h : w;
  final oh = odd ? w : h;
  final out = Uint8List(src.bytes.length);
  for (var y = 0; y < h; y++) {
    for (var x = 0; x < w; x++) {
      final (ox, oy) = switch (quarterTurns) {
        1 => (h - 1 - y, x),
        2 => (w - 1 - x, h - 1 - y),
        _ => (y, w - 1 - x),
      };
      final s = (y * w + x) * ch;
      final o = (oy * ow + ox) * ch;
      for (var c = 0; c < ch; c++) {
        out[o + c] = src.bytes[s + c];
      }
    }
  }
  return Raster(ow, oh, ch, out);
}

const _grid = 48;
const _paperPercentile = 0.9;
const _black = 40.0;
const _white = 250.0;

/// Whitens the paper and deepens the ink of an RGB page, keeping its colours.
///
/// Divides out a smooth illumination surface fitted to the paper, then stretches
/// [_black].. [_white] to the full range with one gain per pixel for all channels.
Raster enhance(Raster rgb) {
  final light = illumination(toGrayscale(rgb));
  final w = rgb.width;
  final h = rgb.height;
  final out = Uint8List(rgb.bytes.length);
  for (var y = 0; y < h; y++) {
    for (var x = 0; x < w; x++) {
      final paper = math.max(light((x + 0.5) / w, (y + 0.5) / h), 1.0);
      final k = (y * w + x) * 3;
      for (var c = 0; c < 3; c++) {
        final flat = rgb.bytes[k + c] * 255 / paper;
        out[k + c] = ((flat - _black) * 255 / (_white - _black)).round().clamp(
          0,
          255,
        );
      }
    }
  }
  return Raster(w, h, 3, out);
}

/// Fits a quadratic surface over the page to the paper brightness of a [_grid]-cell grid.
///
/// Cells darker than the fit (photos, stamps, dense ink) are dropped and the fit repeated until it settles,
/// so only paper shapes the light; too little paper to fit a surface gives a flat light,
/// and the light never exceeds the brightest cell.
double Function(double u, double v) illumination(Raster gray) {
  final cols = math.min(_grid, gray.width);
  final rows = math.min(_grid, gray.height);
  final fine = [
    for (var j = 0; j < rows; j++)
      for (var i = 0; i < cols; i++) _cellPaper(gray, i, j, cols, rows),
  ];
  final cells = <(double, double, double)>[
    for (var k = 0; k < fine.length; k++)
      (
        (k % cols + 0.5) / cols,
        (k ~/ cols + 0.5) / rows,
        fine[k].floorToDouble(),
      ),
  ];
  final brightest = cells.map((c) => c.$3).reduce(math.max);
  double flat(double u, double v) => brightest;
  bool spans(List<(double, double, double)> kept) =>
      kept.map((c) => c.$1).toSet().length >= 3 &&
      kept.map((c) => c.$2).toSet().length >= 3;
  if (!spans(cells)) return flat;
  final noise = _cellNoise(fine, cols);
  var fit = _fitQuadratic(cells);
  for (var round = 0; round < 6; round++) {
    final paper = [
      for (final c in cells)
        if (c.$3 >= fit(c.$1, c.$2)) c,
    ];
    if (!spans(paper)) return flat;
    final last = fit;
    fit = _fitQuadratic(paper);
    // Once a refit moves less than the noise, more rounds only halve plain paper until the surface swings.
    if (cells.every(
      (c) => (fit(c.$1, c.$2) - last(c.$1, c.$2)).abs() < noise,
    )) {
      break;
    }
  }
  final settled = fit;
  return (u, v) => math.min(settled(u, v), brightest);
}

/// Three sigma of cell-to-cell noise, from the median step between side-by-side cells.
double _cellNoise(List<double> cells, int cols) {
  final steps = [
    for (var k = 1; k < cells.length; k++)
      if (k % cols != 0) (cells[k] - cells[k - 1]).abs(),
  ]..sort();
  if (steps.isEmpty) return 0;
  return 3 * steps[steps.length ~/ 2] * 1.4826 / math.sqrt2;
}

double _cellPaper(Raster gray, int i, int j, int cols, int rows) {
  final histogram = List<int>.filled(256, 0);
  final x0 = i * gray.width ~/ cols;
  final x1 = (i + 1) * gray.width ~/ cols;
  final y0 = j * gray.height ~/ rows;
  final y1 = (j + 1) * gray.height ~/ rows;
  for (var y = y0; y < y1; y++) {
    for (var x = x0; x < x1; x++) {
      histogram[gray.bytes[y * gray.width + x]]++;
    }
  }
  // The fraction within the level shows noise that whole levels hide.
  var below = ((x1 - x0) * (y1 - y0) * _paperPercentile).floor();
  for (var v = 0; v < 256; v++) {
    if (below < histogram[v]) return v + below / histogram[v];
    below -= histogram[v];
  }
  return 255;
}

/// Least-squares fit of `a + bu + cv + du² + euv + fv²` to `(u, v, value)` samples.
double Function(double u, double v) _fitQuadratic(
  List<(double, double, double)> samples,
) {
  List<double> terms(double u, double v) => [1, u, v, u * u, u * v, v * v];
  final m = List.generate(6, (_) => List<double>.filled(7, 0));
  for (final (u, v, value) in samples) {
    final t = terms(u, v);
    for (var r = 0; r < 6; r++) {
      for (var c = 0; c < 6; c++) {
        m[r][c] += t[r] * t[c];
      }
      m[r][6] += t[r] * value;
    }
  }
  final [a0, a1, a2, a3, a4, a5] = _solve(m);
  return (u, v) => a0 + a1 * u + a2 * v + a3 * u * u + a4 * u * v + a5 * v * v;
}

/// Solves an augmented n x (n+1) system by Gauss-Jordan elimination with partial pivoting.
List<double> _solve(List<List<double>> m) {
  final n = m.length;
  for (var col = 0; col < n; col++) {
    var pivot = col;
    for (var r = col + 1; r < n; r++) {
      if (m[r][col].abs() > m[pivot][col].abs()) pivot = r;
    }
    final tmp = m[col];
    m[col] = m[pivot];
    m[pivot] = tmp;
    for (var r = 0; r < n; r++) {
      if (r == col) continue;
      final f = m[r][col] / m[col][col];
      for (var c = col; c <= n; c++) {
        m[r][c] -= f * m[col][c];
      }
    }
  }
  return [for (var r = 0; r < n; r++) m[r][n] / m[r][r]];
}
