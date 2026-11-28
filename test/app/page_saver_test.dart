import 'dart:io';

import 'package:flutter/foundation.dart';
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
import 'package:pagescan/store/file_document_store.dart';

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
    'the first page of a new scan creates a dated document holding it',
    () async {
      final photo = photoIn(dir, 'shot');

      final next = await save(
        photo,
        const NewDocument(),
        pageSize: const FixedPageSize(A4()),
      );

      final doc = await only();
      expect(doc.name, 'Scan 13 Nov');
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
    await store.save((await only()).setFilter(ScanFilter.grayscale));

    await save(photoIn(dir, 'b'), InPlaceOf(next.documentId, old.id));

    final page = (await only()).pages.single;
    expect(page.id, old.id);
    expect(page.filter, ScanFilter.grayscale);
    expect(page.originalPath, isNot(old.originalPath));
    expect(store.deletedPaths, containsAll([old.originalPath, old.flatPath]));
  });

  test('a page added after a filter pick takes that filter', () async {
    final next = await save(photoIn(dir, 'a'), const NewDocument());
    await store.save((await only()).setFilter(ScanFilter.blackWhite));

    await save(photoIn(dir, 'b'), next);
    await save(photoIn(dir, 'c'), AfterPage(next.documentId, -1));

    final pages = (await only()).pages;
    expect(pages, hasLength(3));
    expect(pages.map((p) => p.filter), everyElement(ScanFilter.blackWhite));
  });

  test('a retake takes the document filter, not its old page filter', () async {
    final next = await save(photoIn(dir, 'a'), const NewDocument());
    await save(photoIn(dir, 'b'), next);
    final gray = (await only()).setFilter(ScanFilter.grayscale);
    final old = gray.pages[1].copyWith(filter: ScanFilter.blackWhite);
    await store.save(gray.replacePage(old));

    await save(photoIn(dir, 'c'), InPlaceOf(next.documentId, old.id));

    expect((await only()).pages[1].filter, ScanFilter.grayscale);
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

  test(
    'a failed flatten keeps the photo and leaves no empty document',
    () async {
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
    },
  );

  test('a stale save is applied again on the stored copy', () async {
    final next = await save(photoIn(dir, 'a'), const NewDocument());
    store.staleSaves = 1;

    await save(photoIn(dir, 'b'), next);

    expect(store.staleSaves, 0);
    expect((await only()).pages, hasLength(2));
  });

  test(
    'a photo that cannot be deleted after its page is saved still counts',
    () async {
      final next = await save(photoIn(dir, 'a'), const NewDocument());
      final temp = Directory('${dir.path}/temp')..createSync();
      final photo = photoIn(temp, 'b');
      await Process.run('chmod', ['555', temp.path]);
      addTearDown(() => Process.runSync('chmod', ['755', temp.path]));
      final logged = <String?>[];
      final print = debugPrint;
      debugPrint = (m, {wrapWidth}) => logged.add(m);
      try {
        await save(photo, next);
      } finally {
        debugPrint = print;
      }

      expect((await only()).pages, hasLength(2));
      expect(logged, hasLength(1));
      expect(logged.single, contains('(errno 13)'));
      expect(logged.single, isNot(contains(temp.path)));
    },
  );

  group('after a flatten that worked', () {
    late AfterPage next;
    late List<String> before;
    late String photo;

    setUp(() async {
      next = await save(photoIn(dir, 'a'), const NewDocument());
      before = [for (final p in (await only()).pages) p.flatPath];
      flattener.previews = true;
      photo = photoIn(dir, 'b');
    });

    Future<void> expectNothingChanged() async {
      expect(File(photo).existsSync(), isTrue);
      final kept = {
        photo,
        ...before,
        for (final p in (await only()).pages) p.originalPath!,
      };
      expect(dir.listSync().map((e) => e.path).toSet(), kept);
      expect([for (final p in (await only()).pages) p.flatPath], before);
    }

    test('a save stale twice puts everything back', () async {
      store.staleSaves = 2;

      await expectLater(save(photo, next), throwsStateError);

      await expectNothingChanged();
    });

    test('a disk failure before the manifest puts everything back', () async {
      store.saveFailure = const FileSystemException('No space left');

      await expectLater(save(photo, next), throwsA(isA<FileSystemException>()));

      await expectNothingChanged();
    });

    test(
      'a failure the store cannot be asked about leaves the files',
      () async {
        store
          ..saveFailure = const FileSystemException('No space left')
          ..readBackFailure = const FileSystemException('I/O error');

        await expectLater(
          save(photo, next),
          throwsA(isA<FileSystemException>()),
        );

        final flat = flattener.flattened.last.output;
        expect(File(flat).existsSync(), isTrue);
        expect(File(photo).existsSync(), isTrue);
      },
    );

    test('a slot past the last page adds the page at the end', () async {
      final last = await save(photo, AfterPage(next.documentId, 99));

      expect(last.index, 1);
      expect(
        (await only()).pages.last.flatPath,
        flattener.flattened.last.output,
      );
    });
  });

  group('a store that fails after writing the manifest', () {
    late Directory root;
    late _LateFailingStore files;

    setUp(() {
      root = Directory('${dir.path}/documents');
      files = _LateFailingStore(root);
      saver = PageSaver(store: files, flattener: flattener);
    });

    Future<void> expectEveryFileThere() async {
      final pages = (await FileDocumentStore(root).list()).single.pages;
      for (final p in pages) {
        expect(File(p.flatPath).existsSync(), isTrue);
        expect(File(p.originalPath!).existsSync(), isTrue);
      }
    }

    test('keeps the page it added', () async {
      final next = await save(photoIn(dir, 'a'), const NewDocument());
      files.failAfterWrite = true;

      final after = await save(photoIn(dir, 'b'), next);

      expect(after.index, 1);
      await expectEveryFileThere();
    });

    test('keeps a retaken page', () async {
      final next = await save(photoIn(dir, 'a'), const NewDocument());
      final old = (await files.list()).single.pages.single;
      files.failAfterWrite = true;

      await save(photoIn(dir, 'b'), InPlaceOf(next.documentId, old.id));

      await expectEveryFileThere();
    });

    test('a scan deleted before its page is saved keeps the photo', () async {
      final next = await save(photoIn(dir, 'a'), const NewDocument());
      final photo = photoIn(dir, 'b');
      files.beforeSave = () => files.delete(next.documentId);

      await expectLater(save(photo, next), throwsStateError);

      expect(File(photo).existsSync(), isTrue);
    });
  });
}

/// The real store, whose next save writes the manifest and then throws.
class _LateFailingStore extends FileDocumentStore {
  _LateFailingStore(super.root);

  var failAfterWrite = false;

  /// Runs once before the next save.
  Future<void> Function()? beforeSave;

  @override
  Future<ScanDocument> save(ScanDocument document) async {
    final hook = beforeSave;
    beforeSave = null;
    await hook?.call();
    final saved = await super.save(document);
    if (!failAfterWrite) return saved;
    failAfterWrite = false;
    throw const FileSystemException('Could not delete an old file');
  }
}
