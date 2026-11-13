import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:pagescan/core/model/corners.dart';
import 'package:pagescan/core/model/norm_point.dart';
import 'package:pagescan/core/model/page_outline.dart';
import 'package:pagescan/testing/fakes.dart';

import '../../tool/detect_eval.dart';

final _fixture = File('test/detect/fixtures/eval/truth.json');

void main() {
  test('fails a photo where the detector finds nothing', () async {
    final results = await evaluate(_fixture, FakePageDetector());
    expect(results.first.note, 'no page found');
    expect(results.first.pass, isFalse);
  });

  test('fails a page found where the truth says there is none', () async {
    final anywhere = PageOutline(Corners.inset());
    final results = await evaluate(_fixture, FakePageDetector(anywhere));
    expect(results[1].pass, isFalse);
    expect(results[1].note, 'found a page where none is');
  });

  test('rejects ground truth without four corners', () {
    expect(
      () => PhotoTruth.fromJson({
        'file': 'x.jpg',
        'width': 10,
        'height': 10,
        'corners': [
          [1, 1],
        ],
      }),
      throwsFormatException,
    );
  });

  test('compares corners in pixels of the upright photo', () async {
    final dir = Directory.systemTemp.createTempSync('eval');
    addTearDown(() => dir.deleteSync(recursive: true));
    final truth = File('${dir.path}/truth.json')
      ..writeAsStringSync('''
{"tolerance_px": 10, "photos": [{"file": "p.jpg", "width": 1000, "height": 2000,
 "corners": [[100, 200], [900, 200], [900, 1800], [100, 1800]]}]}''');
    final found = PageOutline(
      const Corners(
        topLeft: NormPoint(0.1, 0.104),
        topRight: NormPoint(0.9, 0.1),
        bottomRight: NormPoint(0.9, 0.9),
        bottomLeft: NormPoint(0.1, 0.9),
      ),
    );
    final [result] = await evaluate(truth, FakePageDetector(found));
    expect(result.worstPx, closeTo(8, 1e-6));
    expect(result.pass, isTrue);
  });
}
