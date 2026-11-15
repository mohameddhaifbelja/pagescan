import 'package:flutter/foundation.dart';

/// Runs [body] and returns the lines it sent to [debugPrint]; the hook is restored before returning, as widget tests require.
Future<List<String?>> capturedLog(Future<void> Function() body) async {
  final logged = <String?>[];
  final print = debugPrint;
  debugPrint = (message, {wrapWidth}) => logged.add(message);
  try {
    await body();
  } finally {
    debugPrint = print;
  }
  return logged;
}
