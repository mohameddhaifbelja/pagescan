import 'dart:math' as math;
import 'dart:typed_data';

import '../imaging/raster.dart';
import 'page_render.dart';

/// Pixels darker than this share of the page are ink; the median of the brightest half is paper.
const _inkShare = 0.02;
const _paperShare = 0.75;

/// Paper lands near this level once divided by the local paper estimate.
const _paperLevel = 230;

/// The local paper estimate never drops below this share of the paper, so big dark areas stay dark.
const _meanFloor = 0.4;

/// The white point sits this many paper-noise widths under the paper level.
const _noiseWidths = 4.0;
const _minMargin = 8.0;
const _minContrast = 80.0;

/// Lighter ink joined to a speck must end within 1/this of the long side.
const _reachDivisor = 100;

/// Bends the curve so faint ink stays visible.
const _gamma = 2.0;

/// One gray channel: light divided out as [enhance] and then locally, this page's ink and paper stretched to 0 and 255 on a steep curve, specks cleared.
Raster blackWhite(Raster rgb) {
  final gray = toGrayscale(rgb);
  final lit = _lit(gray);
  final w = gray.width;
  final h = gray.height;
  final floor = _meanFloor * _percentile(_histogram(lit.bytes), _paperShare);
  final radius = math.max(w, h) ~/ 16 + 1;
  final mean = boxMean(lit, radius);
  // Ink raised to its neighbourhood mean no longer drags the second mean below the paper.
  final raised = Uint8List(w * h);
  for (var i = 0; i < raised.length; i++) {
    final m = mean[i].round();
    final v = lit.bytes[i];
    raised[i] = v > m ? v : m;
  }
  final paperNear = boxMean(Raster(w, h, 1, raised), radius);
  final local = Uint8List(w * h);
  for (var i = 0; i < local.length; i++) {
    final v =
        lit.bytes[i] *
        _paperLevel /
        math.max(paperNear[i], math.max(floor, 1.0));
    local[i] = math.min(255, v.round());
  }
  final counts = _histogram(local);
  final paper = math.min(_percentile(counts, _paperShare), _paperLevel);
  final noise = paper - _percentile(counts, (_paperShare + 0.5) / 2);
  final white = paper - math.max(_minMargin, _noiseWidths * noise);
  final ink = math.min(_percentile(counts, _inkShare), white - _minContrast);
  final curve = [
    for (var v = 0; v < 256; v++)
      (255 * math.pow(((v - ink) / (white - ink)).clamp(0.0, 1.0), _gamma))
          .round(),
  ];
  final out = Raster(w, h, 1, Uint8List(w * h));
  for (var i = 0; i < local.length; i++) {
    out.bytes[i] = curve[local[i]];
  }
  _clearSpecks(out);
  return out;
}

/// [gray] divided by the page's illumination surface, so lit paper is near 255.
Raster _lit(Raster gray) {
  final light = illumination(gray);
  final w = gray.width;
  final h = gray.height;
  final out = Uint8List(w * h);
  for (var y = 0; y < h; y++) {
    for (var x = 0; x < w; x++) {
      final paper = math.max(light((x + 0.5) / w, (y + 0.5) / h), 1.0);
      out[y * w + x] = math.min(
        255,
        (gray.bytes[y * w + x] * 255 / paper).round(),
      );
    }
  }
  return Raster(w, h, 1, out);
}

/// Whitens isolated dark specks with a 2-pixel ring for their blurred edge, then isolated light-gray ones.
void _clearSpecks(Raster page) {
  final w = page.width;
  final h = page.height;
  for (final dark in [128, 255]) {
    for (final speck in isolatedSpecks(
      page,
      dark,
      near: dark == 128 ? 224 : null,
      reach: math.max(2, math.max(w, h) ~/ _reachDivisor),
    )) {
      for (final i in speck) {
        final (x, y) = (i % w, i ~/ w);
        for (var ny = math.max(0, y - 2); ny <= math.min(h - 1, y + 2); ny++) {
          page.bytes.fillRange(
            ny * w + math.max(0, x - 2),
            ny * w + math.min(w, x + 3),
            255,
          );
        }
      }
    }
  }
}

List<int> _histogram(Uint8List bytes) {
  final counts = List<int>.filled(256, 0);
  for (final v in bytes) {
    counts[v]++;
  }
  return counts;
}

double _percentile(List<int> counts, double share) {
  final total = counts.reduce((a, b) => a + b);
  var below = (total * share).floor();
  for (var v = 0; v < 256; v++) {
    if (below < counts[v]) return v.toDouble();
    below -= counts[v];
  }
  return 255;
}
