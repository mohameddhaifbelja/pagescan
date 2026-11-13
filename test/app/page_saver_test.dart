import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:pagescan/app/page_saver.dart';
import 'package:pagescan/app/page_slot.dart';
import 'package:pagescan/core/model/corners.dart';
import 'package:pagescan/core/model/page_outline.dart';
import 'package:pagescan/core/model/page_size.dart';
import 'package:pagescan/core/model/page_size_choice.dart';
import 'package:pagescan/core/model/scan_document.dart';
import 'package:pagescan/core/model/scan_filter.dart';
import 'package:pagescan/flatten/raster_io.dart';

import 'app_fakes.dart';

void main() {
  late Directory dir;
  late TempStore store;
  late FileFlattener flattener;
  late PageSaver saver;
  final outline = PageOutline(Corners.inset());

  setUp(() {
    dir = Directory.systemTemp.createTempSync('page_saver');
    store = TempStore(dir, clock: () => DateTime(2026, 11, 13, 9));
    flattener = FileFlattener();
    saver = PageSaver(
      store: store,
      flattener: flattener,
      clock: () => DateTime(2026, 11, 13, 9),
    );
  });
  tearDown(() => dir.deleteSync(recursive: true));

  Future<AfterPage> save(
    String path,
    PageSlot slot, {
    bool owned = true,
    PageSizeChoice pageSize = const AutoPageSize(),
  }) => saver.save(
    photo: (path: path, owned: owned),
    outline: outline,
    pageSize: pageSize,
    slot: slot,
  );

  Future<ScanDocument> only() async => (await store.list()).single;

  test(
    'the first page of a new scan creates a dated draft holding it',
    () async {
      final photo = photoIn(dir, 'shot');

      final next = await save(
        photo,
        const NewDocument(),
        pageSize: const FixedPageSize(A4()),
      );

      final doc = await only();
      expect(doc.name, 'Scan 13 Nov');
      expect(doc.status, DocumentStatus.draft);
      expect(doc.pageSize, const FixedPageSize(A4()));
      final page = doc.pages.single;
      expect(File(photo).existsSync(), isFalse, reason: 'moved into the store');
      expect(File(page.originalPath!).existsSync(), isTrue);
      expect(File(page.flatPath).existsSync(), isTrue);
      expect(flattener.flattened.single.output, page.flatPath);
      expect((next.documentId, next.index), (doc.id, 0));
    },
  );

  test('pages after a selected page land in order after it', () async {
    var next = await save(photoIn(dir, 'a'), const NewDocument());
    next = await save(photoIn(dir, 'b'), next);
    final first = (await only()).pages.first.id;

    next = await save(photoIn(dir, 'c'), AfterPage(next.documentId, 0));
    await save(photoIn(dir, 'd'), next);

    final pages = (await only()).pages;
    expect(pages.first.id, first);
    expect(pages.length, 4);
    expect(next.index, 1);
    expect(
      [
        for (final p in pages)
          flattener.flattened.indexWhere((f) => f.output == p.flatPath),
      ],
      [0, 2, 3, 1],
    );
  });

  test('a retake replaces the page and keeps its id and filter', () async {
    final next = await save(photoIn(dir, 'a'), const NewDocument());
    final old = (await only()).pages.single;
    await store.save((await only()).setFilter(old.id, ScanFilter.grayscale));

    await save(photoIn(dir, 'b'), InPlaceOf(next.documentId, old.id));

    final page = (await only()).pages.single;
    expect(page.id, old.id);
    expect(page.filter, ScanFilter.grayscale);
    expect(page.originalPath, isNot(old.originalPath));
    expect(store.deletedPaths, containsAll([old.originalPath, old.flatPath]));
  });

  test('redone corners keep the stored original and turns', () async {
    final next = await save(photoIn(dir, 'a'), const NewDocument());
    final old = (await only()).pages.single;
    await store.save((await only()).rotatePageRight(old.id));

    await save(
      old.originalPath!,
      InPlaceOf(next.documentId, old.id),
      owned: false,
    );

    final page = (await only()).pages.single;
    expect(page.originalPath, old.originalPath);
    expect(File(old.originalPath!).existsSync(), isTrue);
    expect(page.flatPath, isNot(old.flatPath));
    expect(page.quarterTurns, 1);
  });

  test('a failed flatten keeps the photo and leaves no empty draft', () async {
    final photo = photoIn(dir, 'shot');
    flattener.failure = const FlattenException(
      FlattenFailure.sourceUndecodable,
      'too big',
    );

    await expectLater(
      save(photo, const NewDocument()),
      throwsA(isA<FlattenException>()),
    );

    expect(File(photo).existsSync(), isTrue);
    expect(await store.list(), isEmpty);
    expect(dir.listSync().map((e) => e.path), [photo]);
  });

  test('a stale save is applied again on the stored copy', () async {
    final next = await save(photoIn(dir, 'a'), const NewDocument());
    store.staleNextSave = true;

    await save(photoIn(dir, 'b'), next);

    expect(store.staleNextSave, isFalse);
    expect((await only()).pages, hasLength(2));
  });
}
