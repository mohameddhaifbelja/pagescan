import 'dart:async';
import 'dart:io';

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

  test('an export finishing after dispose is dropped', () async {
    final finish = Completer<ExportedFiles>();
    export.next = (_) => finish.future;
    final running = run();

    flow.dispose();
    finish.complete(exported);
    await running;

    expect(done, isEmpty);
  });

  group('savePageSize', () {
    test('saves the new size', () async {
      final store = InMemoryDocumentStore();
      final doc = await store.save(documentOf(1));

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
