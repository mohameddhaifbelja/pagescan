import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:pagescan/core/model/page_size_choice.dart';
import 'package:pagescan/core/model/scan_document.dart';
import 'package:pagescan/core/model/scan_filter.dart';
import 'package:pagescan/ui/workspace/document_edits.dart';

import 'checking_store.dart';
import 'fakes.dart';

void main() {
  late Directory dir;
  late CheckingStore store;
  late ScanDocument doc;

  setUp(() async {
    dir = Directory.systemTemp.createTempSync('document_edits_test');
    store = CheckingStore();
    doc = await store.seed(
      ScanDocument(
        id: '',
        name: 'Rent contract',
        createdAt: DateTime(2026),
        updatedAt: DateTime(2026),
        pageSize: const AutoPageSize(),
        pages: [
          for (final id in ['a', 'b', 'c']) realPage(dir, id),
        ],
      ),
    );
  });

  tearDown(() => dir.deleteSync(recursive: true));

  List<String> ids(ScanDocument d) => [for (final p in d.pages) p.id];

  test(
    'saveEdit re-reads and re-applies the edit when another save got in first',
    () async {
      store.beforeSave = () =>
          writeBehind(store, doc.id, (d) => d.rename('Lease'));

      final saved = await saveEdit(
        store,
        doc.id,
        (d) => d.setFilter('b', ScanFilter.enhance),
      );

      expect(store.staleSaves, 1);
      expect(saved!.name, 'Lease');
      expect(saved.pages[1].filter, ScanFilter.enhance);
      expect((await store.get(doc.id))!.updatedAt, saved.updatedAt);
    },
  );

  test('saveEdit gives up with StateError after three stale tries', () async {
    store.staleEveryTime = true;

    await expectLater(
      saveEdit(store, doc.id, (d) => d.rename('x')),
      throwsStateError,
    );
    expect(store.staleSaves, 3);
  });

  test(
    'an edit that throws StateError itself runs once, not three times',
    () async {
      var runs = 0;

      await expectLater(
        saveEdit(store, doc.id, (d) {
          runs++;
          throw StateError('bad edit');
        }),
        throwsStateError,
      );
      expect(runs, 1);
    },
  );

  test('saveEdit returns null for a document deleted elsewhere', () async {
    await store.delete(doc.id);

    expect(await saveEdit(store, doc.id, (d) => d.rename('x')), isNull);
  });

  test('onPage skips an edit whose page is gone', () {
    final edit = onPage('zz', (d) => d.removePage('zz'));

    expect(ids(edit(doc)), ['a', 'b', 'c']);
  });

  test('moveBefore places a page in front of another or at the end', () {
    expect(ids(moveBefore('c', 'a')(doc)), ['c', 'a', 'b']);
    expect(ids(moveBefore('a', 'c')(doc)), ['b', 'a', 'c']);
    expect(ids(moveBefore('a', null)(doc)), ['b', 'c', 'a']);
    expect(ids(moveBefore('a', 'zz')(doc)), ['a', 'b', 'c']);
    expect(ids(moveBefore('zz', 'a')(doc)), ['a', 'b', 'c']);
  });
}
