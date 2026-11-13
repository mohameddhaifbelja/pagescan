import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:pagescan/flatten/serial_queue.dart';

void main() {
  test('a job starts only after the one queued before it ends', () async {
    final queue = SerialQueue();
    final first = Completer<void>();
    final events = <String>[];
    final a = queue.run(() async {
      events.add('a start');
      await first.future;
      events.add('a end');
      return 1;
    });
    final b = queue.run(() async {
      events.add('b start');
      return 2;
    });
    await pumpEventQueue();
    expect(events, ['a start']);
    first.complete();
    expect(await a, 1);
    expect(await b, 2);
    expect(events, ['a start', 'a end', 'b start']);
  });

  test('a failed job reports its error and does not stop the next', () async {
    final queue = SerialQueue();
    final failed = queue.run<int>(() async => throw const FormatException('x'));
    final next = queue.run(() async => 'ran');
    await expectLater(failed, throwsFormatException);
    expect(await next, 'ran');
  });
}
