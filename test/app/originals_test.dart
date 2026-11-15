import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pagescan/app/originals.dart';
import 'package:pagescan/core/model/corners.dart';
import 'package:pagescan/core/model/doc_page.dart';
import 'package:pagescan/core/model/page_outline.dart';
import 'package:pagescan/core/model/scan_document.dart';
import 'package:pagescan/store/file_document_store.dart';

void main() {
  late Directory root;
  late FileDocumentStore store;
  var tick = 0;

  setUp(() {
    root = Directory.systemTemp.createTempSync('originals');
    tick = 0;
    store = FileDocumentStore(
      root,
      clock: () => DateTime.utc(2026).add(Duration(minutes: tick++)),
    );
  });
  tearDown(() => root.deleteSync(recursive: true));

  String touch(String path) {
    File(path).writeAsStringSync('x');
    return path;
  }

  /// A stored document whose one page has its original photo on disk when [original].
  Future<ScanDocument> stored(String name, {bool original = true}) async {
    final d = await store.create(name: name);
    return store.save(
      d.insertPageAfter(
        -1,
        DocPage(
          id: 'p',
          originalPath: original ? touch(store.newOriginalPath(d.id)) : null,
          flatPath: touch(store.newFlatPath(d.id)),
          outline: PageOutline(Corners.inset()),
        ),
      ),
    );
  }

  bool exists(String? path) => File(path!).existsSync();

  test(
    'drops the originals of that document only, keeping its pages',
    () async {
      final left = await stored('Left');
      final other = await stored('Other');

      await dropOriginals(store, left.id);

      final page = left.pages.single;
      expect((exists(page.originalPath), exists(page.flatPath)), (false, true));
      expect((await store.get(left.id))!.pages.single.originalPath, isNull);
      expect(exists(other.pages.single.originalPath), isTrue);
    },
  );

  test('a document without originals is not saved again', () async {
    final d = await stored('Done', original: false);
    await dropOriginals(store, d.id);
    expect((await store.get(d.id))!.updatedAt.toUtc(), d.updatedAt.toUtc());
  });

  test('a deleted document is left alone', () async {
    final d = await stored('Gone');
    await store.delete(d.id);
    await dropOriginals(store, d.id);
    expect(await store.list(), isEmpty);
  });

  test('every document still holding originals has them dropped', () async {
    final a = await stored('A');
    final b = await stored('B');
    final none = await stored('None', original: false);

    await dropLeftOriginals(store);

    for (final d in [a, b]) {
      expect(exists(d.pages.single.originalPath), isFalse);
      expect(exists(d.pages.single.flatPath), isTrue);
    }
    expect(
      (await store.get(none.id))!.updatedAt.toUtc(),
      none.updatedAt.toUtc(),
    );
  });

  test('the library order survives dropping the originals', () async {
    for (final name in ['One', 'Two', 'Three']) {
      await stored(name);
    }
    List<String> names(List<ScanDocument> l) => [for (final d in l) d.name];
    final before = names(await store.list());

    await dropLeftOriginals(store);

    expect(names(await store.list()), before);
  });

  test('a document that fails does not stop the others', () async {
    final bad = await stored('Bad');
    final good = await stored('Good');
    final failing = _FailingStore(root, bad.id);
    final log = <String>[];
    final saved = debugPrint;
    debugPrint = (message, {wrapWidth}) => log.add(message!);
    addTearDown(() => debugPrint = saved);

    await dropLeftOriginals(failing);

    expect(exists(good.pages.single.originalPath), isFalse);
    expect(log, ['Dropping original photos failed: StateError']);
  });
}

class _FailingStore extends FileDocumentStore {
  _FailingStore(super.root, this.failId);

  final String failId;

  @override
  Future<ScanDocument> save(ScanDocument document) =>
      document.id == failId ? throw StateError('stale') : super.save(document);
}
