import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:pagescan/core/model/corners.dart';
import 'package:pagescan/core/model/doc_page.dart';
import 'package:pagescan/core/model/page_outline.dart';
import 'package:pagescan/core/model/page_size.dart';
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

    Future<ScanDocument> withPage(ScanDocument d) async {
      final page = DocPage(
        id: 'p',
        originalPath: store.newOriginalPath(d.id),
        flatPath: store.newFlatPath(d.id),
        outline: _outline,
      );
      return store.save(d.insertPageAfter(-1, page));
    }

    test('create stores an empty auto-size draft', () async {
      final d = await store.create(name: 'Scan');
      expect((d.name, d.status), ('Scan', DocumentStatus.draft));
      expect(d.pages, isEmpty);
      expect(d.pageSize, const AutoPageSize());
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
      expect(page.originalPath, isNot(page.flatPath));
    });

    test('delete removes the document and every file it holds', () async {
      final d = await withPage(await store.create(name: 'a'));
      await store.delete(d.id);
      expect(await store.list(), isEmpty);
      expect(store.deletedPaths, [
        d.pages.single.originalPath,
        d.pages.single.flatPath,
      ]);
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

  test('FakePageDetector returns its outline and records each call', () async {
    final detector = FakePageDetector(_outline);
    final frame = LumaFrame(
      bytes: Uint8List(12),
      width: 3,
      height: 3,
      rowStride: 4,
    );
    expect(await detector.detect('/p.jpg'), _outline);
    expect(await detector.detectFrame(frame), _outline);
    expect(detector.detectedPaths, ['/p.jpg']);
    expect(detector.frames, [frame]);
  });

  test('LumaFrame rejects a buffer too small for its rows', () {
    expect(
      () => LumaFrame(bytes: Uint8List(8), width: 3, height: 3, rowStride: 4),
      throwsArgumentError,
    );
    expect(
      () => LumaFrame(bytes: Uint8List(12), width: 5, height: 2, rowStride: 4),
      throwsArgumentError,
    );
  });

  test('FakePageFlattener returns its size and records each call', () async {
    final flattener = FakePageFlattener(const PixelSize(10, 20));
    final size = await flattener.flatten(
      sourcePath: '/o.jpg',
      outline: _outline,
      pageSize: const AutoPageSize(),
      outputPath: '/f.jpg',
    );
    await flattener.render(
      flatPath: '/f.jpg',
      filter: ScanFilter.grayscale,
      quarterTurns: 1,
      outputPath: '/r.jpg',
    );
    expect(size, const PixelSize(10, 20));
    expect(flattener.flattened.single.outline, _outline);
    expect(flattener.rendered.single.filter, ScanFilter.grayscale);
  });
}
