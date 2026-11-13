import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:pagescan/core/model/corners.dart';
import 'package:pagescan/core/model/norm_point.dart';
import 'package:pagescan/core/page_detector.dart';

/// The share of photos the detector must get right; the bar agreed for real photos.
const hitRateBar = 0.9;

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

/// One photo's outcome: [worstPx] is the largest corner miss, null when there was nothing to measure.
typedef PhotoResult = ({String file, bool pass, double? worstPx, String note});

/// Runs [detector] on every photo the [truthFile] lists, in the folder holding it.
Future<List<PhotoResult>> evaluate(
  File truthFile,
  PageDetector detector,
) async {
  final json = jsonDecode(truthFile.readAsStringSync()) as Map<String, Object?>;
  final tolerance = (json['tolerance_px'] as num? ?? 30).toDouble();
  final truths = [
    for (final p in json['photos']! as List<Object?>)
      PhotoTruth.fromJson(p! as Map<String, Object?>),
  ];
  return [
    for (final truth in truths)
      _judge(
        truth,
        (await detector.detect(
          '${truthFile.parent.path}/${truth.file}',
        ))?.corners,
        tolerance,
      ),
  ];
}

PhotoResult _judge(PhotoTruth truth, Corners? found, double tolerance) {
  final expected = truth.corners;
  if (expected == null) {
    return (
      file: truth.file,
      pass: found == null,
      worstPx: null,
      note: found == null
          ? 'no page, as expected'
          : 'found a page where none is',
    );
  }
  if (found == null) {
    return (
      file: truth.file,
      pass: false,
      worstPx: null,
      note: 'no page found',
    );
  }
  final ordered = Corners.fromUnordered([
    for (final p in expected) NormPoint(p.x / truth.width, p.y / truth.height),
  ]).asList;
  final worst = [
    for (var i = 0; i < 4; i++)
      Point(
        (found.asList[i].x - ordered[i].x) * truth.width,
        (found.asList[i].y - ordered[i].y) * truth.height,
      ).magnitude,
  ].reduce(max);
  return (
    file: truth.file,
    pass: worst <= tolerance,
    worstPx: worst,
    note: 'worst corner ${worst.toStringAsFixed(1)} px',
  );
}

/// One line per photo, then the hit rate against [hitRateBar].
String report(List<PhotoResult> results) {
  final hits = results.where((r) => r.pass).length;
  final rate = results.isEmpty ? 0.0 : hits / results.length;
  return [
    for (final r in results) '${r.pass ? 'PASS' : 'FAIL'} ${r.file}: ${r.note}',
    'hit rate $hits/${results.length} = ${(rate * 100).toStringAsFixed(1)}% '
        '(bar ${(hitRateBar * 100).round()}%: ${rate >= hitRateBar ? 'met' : 'not met'})',
  ].join('\n');
}
