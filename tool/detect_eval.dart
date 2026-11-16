import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:opencv_dart/opencv_dart.dart' as cv;

import 'package:pagescan/core/model/corners.dart';
import 'package:pagescan/core/model/norm_point.dart';
import 'package:pagescan/core/model/page_outline.dart';
import 'package:pagescan/core/page_detector.dart';
import 'package:pagescan/detect/polygon.dart';

/// The share of photos the detector must get right; the bar agreed for real photos.
const hitRateBar = 0.9;

/// Default corner tolerance as a share of the photo diagonal: 30 px on a 3072 x 4080 photo.
final defaultTolerance = 30 / sqrt(3072 * 3072 + 4080 * 4080);

/// One photo's ground truth: its upright size and page corners in pixels, or no corners when it shows no page.
class PhotoTruth {
  PhotoTruth(this.file, this.width, this.height, this.corners);

  factory PhotoTruth.fromJson(Map<String, Object?> json) {
    final corners = json['corners'] as List<Object?>?;
    if (corners != null && corners.length != 4) {
      throw FormatException('${json['file']}: corners must hold 4 points');
    }
    return PhotoTruth(
      json['file']! as String,
      json['width']! as int,
      json['height']! as int,
      corners == null
          ? null
          : [
              for (final [x as num, y as num] in corners.cast<List<Object?>>())
                Point(x, y),
            ],
    );
  }

  final String file;
  final int width;
  final int height;
  final List<Point<num>>? corners;
}

/// One photo's outcome: [found] says the detector gave a page; [worstPx] is the largest corner miss, null when there was nothing to measure.
typedef PhotoResult = ({
  String file,
  bool pass,
  bool found,
  double? worstPx,
  String note,
});

/// Bytes of row padding in a frame made from a photo, as camera planes carry.
const _framePadding = 64;

/// Runs [detector] on every photo the [truthFile] lists, in the folder holding it; with [asFrames], on each photo made into a live frame.
Future<List<PhotoResult>> evaluate(
  File truthFile,
  PageDetector detector, {
  bool asFrames = false,
}) async {
  final json = jsonDecode(truthFile.readAsStringSync()) as Map<String, Object?>;
  final tolerance = (json['tolerance'] as num?)?.toDouble() ?? defaultTolerance;
  final truths = [
    for (final p in json['photos']! as List<Object?>)
      PhotoTruth.fromJson(p! as Map<String, Object?>),
  ];
  Future<PageOutline?> find(String path) =>
      asFrames ? detector.detectFrame(photoFrame(path)) : detector.detect(path);
  return [
    for (final truth in truths)
      _judge(
        truth,
        (await find('${truthFile.parent.path}/${truth.file}'))?.corners,
        tolerance,
      ),
  ];
}

/// The photo at [path] as a live frame: upright luma at a quarter of its size, each row padded by [_framePadding] bytes.
LumaFrame photoFrame(String path) {
  final gray = cv.imread(path, flags: cv.IMREAD_REDUCED_GRAYSCALE_4);
  try {
    if (gray.isEmpty) throw UnreadableImageException(path);
    final (width, height) = (gray.cols, gray.rows);
    final stride = width + _framePadding;
    final bytes = Uint8List(stride * height);
    final pixels = gray.data;
    for (var y = 0; y < height; y++) {
      bytes.setRange(y * stride, y * stride + width, pixels, y * width);
    }
    return LumaFrame(
      bytes: bytes,
      width: width,
      height: height,
      rowStride: stride,
    );
  } finally {
    gray.dispose();
  }
}

const _badTruth = 'bad truth';

/// Judges [found] against [truth], allowing a corner miss of [tolerance] times the photo diagonal.
PhotoResult _judge(PhotoTruth truth, Corners? found, double tolerance) {
  final expected = truth.corners;
  if (expected == null) {
    return (
      file: truth.file,
      pass: found == null,
      found: found != null,
      worstPx: null,
      note: found == null
          ? 'no page, as expected'
          : 'found a page where none is',
    );
  }
  final hull = convexHull([
    for (final p in expected) Pt(p.x.toDouble(), p.y.toDouble()),
  ]);
  final badTruth = hull.length != 4
      ? '$_badTruth: not a convex quad'
      : expected.any(
          (p) => p.x < 0 || p.x > truth.width || p.y < 0 || p.y > truth.height,
        )
      ? '$_badTruth: corner outside the photo'
      : null;
  if (badTruth != null) {
    return (
      file: truth.file,
      pass: false,
      found: found != null,
      worstPx: null,
      note: badTruth,
    );
  }
  if (found == null) {
    return (
      file: truth.file,
      pass: false,
      found: false,
      worstPx: null,
      note: 'no page found',
    );
  }
  final pixels = startAtTopLeft(hull);
  final ordered = [
    for (final p in pixels) NormPoint(p.x / truth.width, p.y / truth.height),
  ];
  final allowed = tolerance * sqrt(pow(truth.width, 2) + pow(truth.height, 2));
  // Another start counts only where its corner ties with the top-left one, as on a page near 45 degrees: corners within tolerance move x+y by up to sqrt2 x allowed each.
  final starts = [
    for (var shift = 0; shift < 4; shift++)
      if (pixels[shift].x + pixels[shift].y <=
          pixels[0].x + pixels[0].y + 2 * sqrt2 * allowed)
        shift,
  ];
  final worst = [
    for (final shift in starts)
      [
        for (var i = 0; i < 4; i++)
          Point(
            (found.asList[i].x - ordered[(i + shift) % 4].x) * truth.width,
            (found.asList[i].y - ordered[(i + shift) % 4].y) * truth.height,
          ).magnitude,
      ].reduce(max),
  ].reduce(min);
  return (
    file: truth.file,
    pass: worst <= allowed,
    found: true,
    worstPx: worst,
    note: 'worst corner ${worst.toStringAsFixed(1)} px',
  );
}

/// One line per photo, then the hit rate against [hitRateBar] and the count of wrong pages found.
String report(List<PhotoResult> results) {
  final hits = results.where((r) => r.pass).length;
  final wrong = results
      .where((r) => r.found && !r.pass && !r.note.startsWith(_badTruth))
      .length;
  final bad = results.where((r) => r.note.startsWith(_badTruth)).length;
  final rate = results.isEmpty ? 0.0 : hits / results.length;
  return [
    for (final r in results) '${r.pass ? 'PASS' : 'FAIL'} ${r.file}: ${r.note}',
    'hit rate $hits/${results.length} = ${(rate * 100).toStringAsFixed(1)}% '
        '(bar ${(hitRateBar * 100).round()}%: ${rate >= hitRateBar ? 'met' : 'not met'}); '
        'wrong page found $wrong/${results.length}; '
        'bad truth $bad/${results.length}',
  ].join('\n');
}
