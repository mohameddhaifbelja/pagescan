import 'dart:math' as math;
import 'dart:typed_data';

import '../imaging/raster.dart';

/// Darker than this luma, a pixel at the border is not white paper.
const _dark = 200;

/// The deepest a band reaches into the page, as a share of the page across that side.
const _maxDepthShare = 0.05;

/// The shortest stretch along a side that counts as a band, as a share of the side.
const _minLengthShare = 0.1;

/// How far from a corner a band may start, as a share of the side.
const _cornerShare = 0.05;

/// Whitens smooth dark strips (desk, shadow) along a side from a corner, at most [_maxDepthShare] deep.
Raster whitenBorderBands(Raster rgb) {
  final out = Uint8List.fromList(rgb.bytes);
  final w = rgb.width;
  final h = rgb.height;
  final sides = <(int, int, int Function(int i, int d))>[
    (w, h, (i, d) => d * w + i),
    (w, h, (i, d) => (h - 1 - d) * w + i),
    (h, w, (i, d) => i * w + d),
    (h, w, (i, d) => i * w + w - 1 - d),
  ];
  for (final (length, across, at) in sides) {
    final maxDepth = (across * _maxDepthShare).floor();
    if (maxDepth < 1) continue;
    bool dark(int i, int d) {
      final k = at(i, d) * 3;
      return (77 * out[k] + 150 * out[k + 1] + 29 * out[k + 2]) >> 8 < _dark;
    }

    final runs = [
      for (var i = 0; i < length; i++)
        () {
          var d = 0;
          while (d <= maxDepth && dark(i, d)) {
            d++;
          }
          return d;
        }(),
    ];
    final depth = _bandDepth(runs, maxDepth);
    if (depth == null) continue;
    for (var i = 0; i < length; i++) {
      final reach = math.min(depth(i), maxDepth);
      for (var d = 0; d < reach; d++) {
        out.fillRange(at(i, d) * 3, at(i, d) * 3 + 3, 255);
      }
    }
  }
  return Raster(w, h, 3, out);
}

/// Whitening depth along the side from the running median of [runs], or null when they hold no band.
int Function(int i)? _bandDepth(List<int> runs, int maxDepth) {
  final n = runs.length;
  final half = math.max(2, n ~/ 100);
  final smooth = [
    for (var i = 0; i < n; i++)
      () {
        final window = runs.sublist(
          math.max(0, i - half),
          math.min(n, i + half + 1),
        )..sort();
        return window[window.length ~/ 2];
      }(),
  ];
  bool inBand(int i) => smooth[i] >= 1 && smooth[i] <= maxDepth;
  for (final forward in [true, false]) {
    int at(int step) => forward ? step : n - 1 - step;
    var step = 0;
    while (step < n * _cornerShare && !inBand(at(step))) {
      step++;
    }
    final start = step;
    while (step < n && inBand(at(step))) {
      step++;
    }
    if (step - start < n * _minLengthShare) continue;
    var agree = 0;
    for (var s = start; s < step; s++) {
      if ((runs[at(s)] - smooth[at(s)]).abs() <= 3) agree++;
    }
    if (agree < 0.8 * (step - start)) continue;
    final depths = [for (var s = start; s < step; s++) smooth[at(s)]];
    // A full-length band of one even depth is print (bar, frame, rule), not desk.
    if (step - start >= 0.9 * n &&
        depths.reduce(math.max) - depths.reduce(math.min) <= 1) {
      continue;
    }
    final (from, to) = forward ? (start, step - 1) : (n - step, n - 1 - start);
    return (i) => i < from || i > to ? 0 : smooth[i] + 2;
  }
  return null;
}
