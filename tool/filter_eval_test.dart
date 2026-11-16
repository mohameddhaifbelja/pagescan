import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'filter_eval.dart';

/// Run: tool/flutter.sh test tool/filter_eval_test.dart --dart-define=truth=/abs/truth.json [--dart-define=out=/abs/dir] [--dart-define=limit=N] [--dart-define=sheets=N] [--dart-define=max=1600]
void main() {
  const truth = String.fromEnvironment('truth');
  const out = String.fromEnvironment('out');
  const limit = int.fromEnvironment('limit');
  const sheets = int.fromEnvironment('sheets', defaultValue: 10);
  const maxDimension = int.fromEnvironment('max', defaultValue: 1600);

  test('page style scores', () {
    expect(truth, isNotEmpty, reason: 'pass --dart-define=truth=<truth.json>');
    final outDir = out.isEmpty ? null : Directory(out).absolute;
    expect(
      outDir == null || !outDir.path.startsWith('${Directory.current.path}/'),
      isTrue,
      reason: 'out must be outside the repo',
    );
    outDir?.createSync(recursive: true);
    final results = evaluateStyles(
      File(truth),
      limit: limit,
      maxDimension: maxDimension,
      out: outDir,
      sheets: sheets,
    );
    stdout.writeln(summary(results));
    expect(results, isNotEmpty);
  }, timeout: const Timeout(Duration(hours: 2)));
}
