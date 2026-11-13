import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:pagescan/core/model/corners.dart';
import 'package:pagescan/core/model/doc_page.dart';
import 'package:pagescan/core/model/norm_point.dart';
import 'package:pagescan/core/model/page_outline.dart';
import 'package:pagescan/core/model/page_size_choice.dart';
import 'package:pagescan/core/model/scan_document.dart';
import 'package:pagescan/core/model/scan_filter.dart';
import 'package:pagescan/core/page_detector.dart';
import 'package:pagescan/testing/fakes.dart';

final _outline = PageOutline(Corners.inset());

void main() {
  group('InMemoryDocumentStore', () {
    late DateTime now;
    late InMemoryDocumentStore store;

    setUp(() {
      now = DateTime.utc(2026, 11, 13);
      store = InMemoryDocumentStore(clock: () => now);
    });

    DocPage pageWith(String id, String documentId) => DocPage(
      id: id,
      originalPath: store.newOriginalPath(documentId),
      flatPath: store.newFlatPath(documentId),
      outline: _outline,
    );

    Future<ScanDocument> withPage(ScanDocument d) =>
        store.save(d.insertPageAfter(-1, pageWith('p', d.id)));

    test('create stores an empty auto-size draft', () async {
      final d = await store.create(name: 'Scan');
      expect(
        (d.name, d.status, d.pageSize, d.pages.length),
        ('Scan', DocumentStatus.draft, const AutoPageSize(), 0),
      );
      expect((d.createdAt, d.updatedAt), (now, now));
      expect((await store.get(d.id))?.name, 'Scan');
      expect(await store.get('missing'), isNull);
    });

    test('save stamps updatedAt and list puts the newest first', () async {
      final a = await store.create(name: 'a');
      now = now.add(const Duration(minutes: 1));
      await store.create(name: 'b');
      now = now.add(const Duration(minutes: 1));
      final saved = await store.save(a.rename('a2'));
      expect(saved.updatedAt, now);
      expect([for (final d in await store.list()) d.name], ['a2', 'b']);
    });

    test('saving a finished document deletes its original photos', () async {
      final d = await withPage(await store.create(name: 'a'));
      final page = d.pages.single;
      await store.save(d.finish());
      expect(store.deletedPaths, [page.originalPath]);
    });

    test('save rejects an unknown document', () async {
      final stranger = ScanDocument(
        id: 'nope',
        name: 'x',
        createdAt: now,
        updatedAt: now,
        pageSize: const AutoPageSize(),
      );
      expect(store.save(stranger), throwsStateError);
      expect(await store.list(), isEmpty);
    });

    test('save rejects a stale copy after another save', () async {
      final d = await store.create(name: 'a');
      final saved = await store.save(d.rename('b'));
      expect(saved.updatedAt.isAfter(d.updatedAt), isTrue);
      expect(store.save(d.rename('c')), throwsStateError);
      expect((await store.get(d.id))?.name, 'b');
      expect((await store.save(saved.rename('c'))).name, 'c');
    });

    test('save accepts a copy that went through JSON', () async {
      now = DateTime(2026, 11, 13, 9);
      final d = await store.create(name: 'a');
      final copy = ScanDocument.fromJson(d.toJson()).rename('b');
      expect(copy.updatedAt.isUtc, isNot(d.updatedAt.isUtc));
      expect((await store.save(copy)).name, 'b');
    });

    test('a stale save after finish keeps the document finished', () async {
      final d = await withPage(await store.create(name: 'a'));
      await store.save(d.finish());
      expect(store.save(d), throwsStateError);
      expect((await store.get(d.id))?.status, DocumentStatus.finished);
      expect(store.deletedPaths, [d.pages.single.originalPath]);
    });

    test('reordering pages deletes nothing', () async {
      final d = await withPage(await store.create(name: 'a'));
      final two = await store.save(d.insertPageAfter(0, pageWith('q', d.id)));
      await store.save(two.movePage(0, 1));
      expect(store.deletedPaths, isEmpty);
    });

    test(
      'replacing a page with new files deletes exactly the old pair',
      () async {
        final d = await withPage(await store.create(name: 'a'));
        final old = d.pages.single;
        final retaken = old.copyWith(
          originalPath: store.newOriginalPath(d.id),
          flatPath: store.newFlatPath(d.id),
        );
        await store.save(d.replacePage(retaken));
        expect(store.deletedPaths, [old.originalPath, old.flatPath]);
      },
    );

    test('removing a page keeps a file another page still uses', () async {
      final d = await withPage(await store.create(name: 'a'));
      final shared = d.pages.single;
      final twin = DocPage(
        id: 'twin',
        originalPath: shared.originalPath,
        flatPath: store.newFlatPath(d.id),
        outline: _outline,
      );
      final two = await store.save(d.insertPageAfter(0, twin));
      await store.save(two.removePage('twin'));
      expect(store.deletedPaths, [twin.flatPath]);
    });

    test('delete removes the document and every file it holds', () async {
      final page = (await withPage(await store.create(name: 'a'))).pages[0];
      await store.delete('doc-0');
      expect(await store.list(), isEmpty);
      expect(store.deletedPaths, [page.originalPath, page.flatPath]);
    });

    test('changes fires after create, save and delete', () async {
      var count = 0;
      store.changes.listen((_) => count++);
      final d = await store.create(name: 'a');
      await store.save(d);
      await store.delete(d.id);
      await Future<void>.delayed(Duration.zero);
      expect(count, 3);
    });
  });
  test('FakePageFlattener rejects an invalid outline', () async {
    final folded = PageOutline(
      Corners.inset(),
      top: const [NormPoint(0.7, 0.1), NormPoint(0.3, 0.1)],
    );
    final flatten = FakePageFlattener().flatten;
    expect(
      flatten(
        sourcePath: '/o.jpg',
        outline: folded,
        pageSize: const AutoPageSize(),
        outputPath: '/f.jpg',
      ),
      throwsArgumentError,
    );
    expect(
      await flatten(
        sourcePath: '/o.jpg',
        outline: _outline,
        pageSize: const AutoPageSize(),
        outputPath: '/f.jpg',
      ),
      FakePageFlattener().size,
    );
  });

  test('FakePageFlattener takes a render size cap like the real one', () async {
    await FakePageFlattener().render(
      flatPath: '/f.jpg',
      filter: ScanFilter.enhance,
      quarterTurns: 1,
      outputPath: '/p.jpg',
      maxDimension: 800,
    );
  });

  test('FakePageFlattener throws its failure from flatten', () async {
    final flattener = FakePageFlattener()
      ..failure = const FileSystemException('full');
    expect(
      flattener.flatten(
        sourcePath: '/o.jpg',
        outline: _outline,
        pageSize: const AutoPageSize(),
        outputPath: '/f.jpg',
      ),
      throwsA(isA<FileSystemException>()),
    );
  });

  test('FakePageDetector throws its failure for photos only', () async {
    final detector = FakePageDetector(_outline)
      ..failure = UnreadableImageException('/o.jpg');
    expect(detector.detect('/o.jpg'), throwsA(isA<UnreadableImageException>()));
    final frame = LumaFrame(
      bytes: Uint8List(4),
      width: 2,
      height: 2,
      rowStride: 2,
    );
    expect(await detector.detectFrame(frame), _outline);
  });

  test(
    'InMemoryDocumentStore.load reports its documents and unreadable count',
    () async {
      final store = InMemoryDocumentStore()..unreadable = 2;
      final d = await store.create(name: 'Scan');
      final library = await store.load();
      expect([for (final x in library.documents) x.id], [d.id]);
      expect(library.unreadable, 2);
    },
  );

  test('FakePageFlattener records every flatten and render', () async {
    final flattener = FakePageFlattener();
    await flattener.flatten(
      sourcePath: '/o.jpg',
      outline: _outline,
      pageSize: const AutoPageSize(),
      outputPath: '/f.jpg',
    );
    await flattener.render(
      flatPath: '/f.jpg',
      filter: ScanFilter.grayscale,
      quarterTurns: 3,
      outputPath: '/p.jpg',
      maxDimension: 900,
    );
    final flatten = flattener.flattens.single;
    expect((flatten.sourcePath, flatten.outputPath), ('/o.jpg', '/f.jpg'));
    expect(flatten.outline, _outline);
    final render = flattener.renders.single;
    expect(
      (
        render.flatPath,
        render.filter,
        render.quarterTurns,
        render.maxDimension,
      ),
      ('/f.jpg', ScanFilter.grayscale, 3, 900),
    );
  });

  test('FakePageDetector records the photos it was asked about', () async {
    final detector = FakePageDetector();
    await detector.detect('/a.jpg');
    await detector.detect('/b.jpg');
    expect(detector.photos, ['/a.jpg', '/b.jpg']);
  });
}
