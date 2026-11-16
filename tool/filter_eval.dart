import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:pagescan/core/model/corners.dart';
import 'package:pagescan/core/model/norm_point.dart';
import 'package:pagescan/core/model/page_outline.dart';
import 'package:pagescan/core/model/page_size_choice.dart';
import 'package:pagescan/core/model/scan_filter.dart';
import 'package:pagescan/flatten/mesh_warp.dart';
import 'package:pagescan/flatten/output_size.dart';
import 'package:pagescan/flatten/page_mapping.dart';
import 'package:pagescan/flatten/page_render.dart';
import 'package:pagescan/flatten/raster_io.dart';
import 'package:pagescan/imaging/raster.dart';

import 'detect_eval.dart';

/// What a page style scored on one page; all but [ms] are read from the rendered page alone.
typedef StyleScore = ({
  double paper,
  double evenness,
  double specks,
  double midtones,
  double ms,
});

/// A page style the eval renders: the app's [ScanFilter]s plus the old hard threshold.
typedef Style = ({String name, Raster Function(Raster flat) render});

/// The old Black & white, kept only for comparison and slower than the code it replaced: ink is 15% below the mean of a window 1/8 of the page wide.
Raster oldBlackWhite(Raster flat) {
  final gray = toGrayscale(flat);
  final mean = boxMean(gray, max(gray.width, gray.height) ~/ 16 + 1);
  return Raster(
    gray.width,
    gray.height,
    1,
    Uint8List.fromList([
      for (var i = 0; i < mean.length; i++)
        gray.bytes[i] <= mean[i] * 0.85 ? 0 : 255,
    ]),
  );
}

final styles = <Style>[
  for (final f in ScanFilter.values)
    (name: f.name, render: (flat) => renderPage(flat, f, 0)),
  (name: 'oldBlackWhite', render: oldBlackWhite),
];

const _cells = 16;
const _dark = 128;
const _nearBlack = 32;
const _nearWhite = 224;

/// Creates [path] and returns it, or throws if it resolves into [repo] (default: the working directory); a folder this call made is removed again.
Directory outsideRepo(String path, {Directory? repo}) {
  final root = (repo ?? Directory.current).resolveSymbolicLinksSync();
  final dir = Directory(path).absolute;
  final made = !dir.existsSync();
  dir.createSync(recursive: true);
  final target = dir.resolveSymbolicLinksSync();
  if (target == root || target.startsWith('$root/')) {
    if (made && dir.listSync().isEmpty) dir.deleteSync();
    throw ArgumentError.value(path, 'out', 'must be outside the repo');
  }
  return dir;
}

/// Scores [page], which took [ms] to render.
StyleScore measure(Raster page, {double ms = 0}) {
  final gray = page.channels == 1 ? page : toGrayscale(page);
  final w = gray.width;
  final h = gray.height;
  final cellLevels = [
    for (var j = 0; j < _cells; j++)
      for (var i = 0; i < _cells; i++)
        _percentile(
          _histogram(
            gray,
            i * w ~/ _cells,
            (i + 1) * w ~/ _cells,
            j * h ~/ _cells,
            (j + 1) * h ~/ _cells,
          ),
          0.75,
        ),
  ]..sort();
  final all = _histogram(gray, 0, w, 0, h);
  var mid = 0;
  for (var v = _nearBlack + 1; v < _nearWhite; v++) {
    mid += all[v];
  }
  return (
    paper: _percentile(all, 0.75),
    evenness:
        cellLevels[(cellLevels.length * 0.9).floor()] -
        cellLevels[(cellLevels.length * 0.1).floor()],
    specks: isolatedSpecks(gray, _dark).length / (w * h / 1e6),
    midtones: mid / (w * h),
    ms: ms,
  );
}

List<int> _histogram(Raster gray, int x0, int x1, int y0, int y1) {
  final counts = List<int>.filled(256, 0);
  for (var y = y0; y < y1; y++) {
    for (var x = x0; x < x1; x++) {
      counts[gray.bytes[y * gray.width + x]]++;
    }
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

/// Pixels of white between pages on a sheet.
const gap = 16;

/// [pages] in a row on a white RGB sheet, top-aligned.
Raster sideBySide(List<Raster> pages) {
  final width =
      pages.map((p) => p.width).reduce((a, b) => a + b) +
      gap * (pages.length - 1);
  final height = pages.map((p) => p.height).reduce(max);
  final out = Uint8List(width * height * 3)
    ..fillRange(0, width * height * 3, 255);
  var left = 0;
  for (final p in pages) {
    for (var y = 0; y < p.height; y++) {
      for (var x = 0; x < p.width; x++) {
        final s = (y * p.width + x) * p.channels;
        final o = (y * width + left + x) * 3;
        for (var c = 0; c < 3; c++) {
          out[o + c] = p.bytes[s + (p.channels == 1 ? 0 : c)];
        }
      }
    }
    left += p.width + gap;
  }
  return Raster(width, height, 3, out);
}

/// The flat page the app makes from the photo at [path] with the truth [corners], shrunk to [maxDimension] when above 0.
Raster flatPage(String path, List<Point<num>> corners, int maxDimension) {
  final src = readRgb(path);
  final outline = PageOutline(
    Corners.fromUnordered([
      for (final p in corners) NormPoint(p.x / src.width, p.y / src.height),
    ]),
  );
  checkOutline(outline);
  final size = outputSize(outline, const AutoPageSize(), src.width, src.height);
  final map = PageMapping(outline, src.width, src.height);
  final flat = warpMesh(src, map, size.width, size.height);
  return maxDimension > 0 ? shrinkToFit(flat, maxDimension) : flat;
}

/// Scores every style on each photo with corners in [truthFile], up to [limit]; the first [sheets] get a sheet in [out].
List<Map<String, StyleScore>> evaluateStyles(
  File truthFile, {
  int limit = 0,
  int maxDimension = 1600,
  Directory? out,
  int sheets = 0,
}) {
  final json = jsonDecode(truthFile.readAsStringSync()) as Map<String, Object?>;
  final truths = [
    for (final p in json['photos']! as List<Object?>)
      PhotoTruth.fromJson(p! as Map<String, Object?>),
  ].where((t) => t.corners != null).toList();
  final results = <Map<String, StyleScore>>[];
  for (final truth in limit > 0 ? truths.take(limit) : truths) {
    final Raster flat;
    try {
      flat = flatPage(
        '${truthFile.parent.path}/${truth.file}',
        truth.corners!,
        maxDimension,
      );
    } on ArgumentError {
      stdout.writeln('skipped a photo whose corners bound no page');
      continue;
    }
    final pages = <String, Raster>{};
    final scores = <String, StyleScore>{};
    for (final s in styles) {
      final watch = Stopwatch()..start();
      final page = s.render(flat);
      final ms = watch.elapsedMicroseconds / 1000;
      pages[s.name] = page;
      scores[s.name] = measure(page, ms: ms);
    }
    if (out != null && results.length < sheets) {
      final sheet = sideBySide([
        for (final name in ['original', 'oldBlackWhite', 'blackWhite'])
          shrinkToFit(pages[name]!, 1200),
      ]);
      writeJpeg(sheet, '${out.path}/sheet_${results.length + 1}.jpg');
    }
    results.add(scores);
    stdout.writeln(_line(results.length, scores));
  }
  return results;
}

String _line(int index, Map<String, StyleScore> scores) => [
  '#$index',
  for (final MapEntry(:key, :value) in scores.entries) '$key ${_fmt(value)}',
].join(' | ');

String _fmt(StyleScore s) =>
    'paper ${s.paper.toStringAsFixed(0)} even ${s.evenness.toStringAsFixed(0)} '
    'specks ${s.specks.toStringAsFixed(1)} mid ${(s.midtones * 100).toStringAsFixed(1)}% '
    '${s.ms.toStringAsFixed(0)} ms';

/// Per style over all photos: the mean of each score, render time as the median.
String summary(List<Map<String, StyleScore>> results) {
  double mean(Iterable<double> v) => v.reduce((a, b) => a + b) / v.length;
  double median(Iterable<double> v) {
    final s = v.toList()..sort();
    return s[s.length ~/ 2];
  }

  return [
    'mean over ${results.length} pages (render time: median):',
    for (final s in styles)
      '${s.name.padRight(14)} ${_fmt((paper: mean(results.map((r) => r[s.name]!.paper)), evenness: mean(results.map((r) => r[s.name]!.evenness)), specks: mean(results.map((r) => r[s.name]!.specks)), midtones: mean(results.map((r) => r[s.name]!.midtones)), ms: median(results.map((r) => r[s.name]!.ms))))}',
  ].join('\n');
}
