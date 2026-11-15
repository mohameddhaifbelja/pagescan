import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:pagescan/detect/opencv_page_detector.dart';

import '../../tool/detect_eval.dart';

final _fixture = File('test/detect/fixtures/eval/truth.json');

void main() {
  test('judges the fixture photos with the OpenCV detector', () async {
    final results = await evaluate(_fixture, const OpenCvPageDetector());
    expect(
      {for (final r in results) r.file: r.pass},
      {'page.jpg': true, 'blank.jpg': true, 'off_by_50px.jpg': false},
    );
    expect(results.first.worstPx, lessThan(4));
    expect(results.last.worstPx, greaterThan(40));
  });

  test('judges the fixture photos made into live frames', () async {
    final results = await evaluate(
      _fixture,
      const OpenCvPageDetector(),
      asFrames: true,
    );
    expect(
      {for (final r in results) r.file: r.pass},
      {'page.jpg': true, 'blank.jpg': true, 'off_by_50px.jpg': false},
    );
  });

  test('reports each photo and the hit rate against the bar', () async {
    final results = await evaluate(_fixture, const OpenCvPageDetector());
    final lines = report(results).split('\n');
    expect(lines.first, startsWith('PASS page.jpg: worst corner'));
    expect(lines[1], 'PASS blank.jpg: no page, as expected');
    expect(lines[2], startsWith('FAIL off_by_50px.jpg: worst corner'));
    expect(
      lines.last,
      'hit rate 2/3 = 66.7% (bar 90%: not met); wrong page found 1/3; bad truth 0/3',
    );
  });
}
