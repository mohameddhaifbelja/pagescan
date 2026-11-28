import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pagescan/core/model/page_size.dart';
import 'package:pagescan/core/model/page_size_choice.dart';
import 'package:pagescan/export/document_exporter.dart';
import 'package:pagescan/export/export_exception.dart';
import 'package:pagescan/testing/fakes.dart';
import 'package:pagescan/ui/export/export_done_screen.dart';
import 'package:pagescan/ui/export/export_flow.dart';

import 'export_fakes.dart';

late FakeExport export;
late FakeSharer sharer;
late FakeSaver saver;
late List<ExportDone> done;
late ExportFlow flow;

Future<void> run({
  String fileName = 'Rent contract',
  ExportFormat format = ExportFormat.pdf,
  ExportDestination destination = ExportDestination.shared,
}) => flow.run(
  documentOf(3),
  fileName: fileName,
  format: format,
  destination: destination,
);

void main() {
  setUp(() {
    export = FakeExport();
    sharer = FakeSharer();
    saver = FakeSaver();
    done = [];
    flow = ExportFlow(
      export: export.call,
      sharer: sharer,
      saver: saver,
      onDone: done.add,
    );
  });

  test('sharing exports what the user chose and reports done', () async {
    await run(fileName: 'Bills/2026', format: ExportFormat.images);

    expect(export.calls.single.fileName, 'Bills/2026');
    expect(export.calls.single.format, ExportFormat.images);
    expect(sharer.shared, [exported]);
    expect(done.single.fileName, 'Bills_2026');
    expect(done.single.destination, ExportDestination.shared);
    expect(flow.phase, isA<ExportIdle>());
  });

  test('closing the share sheet without an app is not done', () async {
    sharer.picked = false;

    await run();

    expect(done, isEmpty);
    expect(flow.phase, isA<ExportIdle>());
  });

  test('saving puts the files in Downloads and reports done', () async {
    await run(destination: ExportDestination.downloads);

    expect(saver.saved, [exported]);
    expect(done.single.destination, ExportDestination.downloads);
  });

  test('reports each page while working and goes idle on cancel', () async {
    final finish = Completer<ExportedFiles>();
    export.next = (onPage) {
      onPage!(2, 3);
      return finish.future;
    };

    final running = run();
    final working = flow.phase as ExportWorking;
    expect((working.page, working.pageCount, flow.busy), (2, 3, true));

    finish.completeError(const ExportCancelledException());
    await running;

    expect(flow.phase, isA<ExportIdle>());
    expect(sharer.shared, isEmpty);
  });

  for (final (name, failure, message) in [
    (
      'a page',
      PageRenderException(2, 'decoder'),
      'Page 2 could not be prepared.',
    ),
    (
      'the disk',
      const FileSystemException('full'),
      'Could not write the file. Check there is free space and try again.',
    ),
  ]) {
    test(
      'a failure of $name is worded for people and retries the same export',
      () async {
        export.next = (_) async => throw failure;
        await run(destination: ExportDestination.downloads);

        expect((flow.phase as ExportFailed).message, message);

        export.next = (_) async => exported;
        (flow.phase as ExportFailed).retry();
        await pumpEventQueue();

        expect(export.calls, hasLength(2));
        expect(done.single.destination, ExportDestination.downloads);
      },
    );
  }

  test('a failed save to Downloads keeps its reason', () async {
    saver.failure = const SaveToDownloadsException('needs Android 10');

    await run(destination: ExportDestination.downloads);

    expect((flow.phase as ExportFailed).message, 'needs Android 10');
    expect(done, isEmpty);
  });

  for (final destination in ExportDestination.values) {
    test(
      'a plain exception while ${destination.name} fails the export instead of sending forever',
      () async {
        sharer.failure = Exception('channel gone');
        saver.failure = Exception('channel gone');

        await run(destination: destination);

        final failed = flow.phase as ExportFailed;
        expect(
          failed.message,
          'Something went wrong while exporting. Try again.',
        );
        expect(flow.busy, isFalse);

        sharer.failure = null;
        saver.failure = null;
        failed.retry();
        await pumpEventQueue();
        expect(done.single.destination, destination);
      },
    );
  }

  test('a plain exception logs its type, never the file name', () async {
    final lines = <String?>[];
    final print = debugPrint;
    debugPrint = (message, {wrapWidth}) => lines.add(message);
    try {
      sharer.failure = Exception('/cache/export/Medical results Jan.pdf');
      await run(fileName: 'Medical results Jan');
    } finally {
      debugPrint = print;
    }

    expect(lines, ['Export failed: _Exception']);
  });

  test('an export finishing after dispose is dropped', () async {
    final finish = Completer<ExportedFiles>();
    export.next = (_) => finish.future;
    final running = run();

    flow.dispose();
    finish.complete(exported);
    await running;

    expect(done, isEmpty);
  });

  test('an unexpected error fails the export and is still reported', () async {
    export.next = (_) async => throw StateError('bad quarter turns');

    await expectLater(run(), throwsStateError);

    final failed = flow.phase as ExportFailed;
    expect(failed.message, 'Something went wrong while exporting. Try again.');
    expect(flow.busy, isFalse);
  });

  test('leaving mid-export cancels it and opens no share sheet', () async {
    final finish = Completer<ExportedFiles>();
    export.next = (_) => finish.future;
    final running = run();

    flow.dispose();
    expect(export.calls.single.cancellation!.isCancelled, isTrue);
    finish.complete(exported);
    await running;

    expect(sharer.shared, isEmpty);
  });

  test('a second run while one is working is ignored', () async {
    final finish = Completer<ExportedFiles>();
    export.next = (_) => finish.future;

    final first = run();
    final second = run();
    finish.complete(exported);
    await Future.wait([first, second]);

    expect(export.calls, hasLength(1));
    expect(sharer.shared, hasLength(1));
  });

  test('a cancel that lands as the export finishes shares nothing', () async {
    export.next = (_) async {
      export.calls.single.cancellation!.cancel();
      return exported;
    };

    await run();

    expect(sharer.shared, isEmpty);
    expect(done, isEmpty);
    expect(flow.phase, isA<ExportIdle>());
  });

  test(
    'while the share sheet is open the export cannot be cancelled',
    () async {
      sharer.open = Completer<bool>();
      final running = run();
      await pumpEventQueue();

      expect(flow.phase, isA<ExportSending>());
      expect(flow.busy, isTrue);

      sharer.open!.complete(true);
      await running;
      expect(done, hasLength(1));
    },
  );

  test(
    'a failure reported from outside leaves a running export alone',
    () async {
      final finish = Completer<ExportedFiles>();
      export.next = (_) => finish.future;
      final running = run();

      flow.fail('Could not save the page size.', () {});

      expect(flow.phase, isA<ExportWorking>());
      expect(flow.busy, isTrue);
      finish.complete(exported);
      await running;
    },
  );

  group('savePageSize', () {
    test('saves the new size', () async {
      final store = InMemoryDocumentStore();
      final doc = await store.create(name: 'Rent contract');

      final saved = await savePageSize(store, doc, const FixedPageSize(A4()));

      expect(saved.pageSize, const FixedPageSize(A4()));
      expect((await store.get(doc.id))!.pageSize, const FixedPageSize(A4()));
    });

    test('a stale copy is re-read and saved again', () async {
      final store = StaleOnceStore();
      final stored = await store.create(name: 'Rent contract');

      final saved = await savePageSize(
        store,
        stored,
        const FixedPageSize(Letter()),
      );

      expect(store.saves, 2);
      expect(saved.pageSize, const FixedPageSize(Letter()));
    });

    test('a deleted document fails loudly', () async {
      await expectLater(
        savePageSize(StaleOnceStore(), documentOf(1), const AutoPageSize()),
        throwsStateError,
      );
    });
  });
}
