import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:pagescan/detect/opencv_page_detector.dart';

import 'detect_eval.dart';

/// Run: tool/flutter.sh test tool/eval_photos_test.dart --dart-define=truth=/path/to/truth.json [--dart-define=frames=true]
void main() {
  const truth = String.fromEnvironment('truth');
  const frames = bool.fromEnvironment('frames');

  test(
    'detector hit rate${frames ? ' on live frames' : ''}',
    () async {
      expect(
        truth,
        isNotEmpty,
        reason: 'pass --dart-define=truth=<truth.json>',
      );
      final results = await evaluate(
        File(truth),
        const OpenCvPageDetector(),
        asFrames: frames,
      );
      stdout.writeln(report(results));
      final hits = results.where((r) => r.pass).length;
      expect(hits / results.length, greaterThanOrEqualTo(hitRateBar));
    },
    timeout: const Timeout(Duration(minutes: 10)),
  );
}
