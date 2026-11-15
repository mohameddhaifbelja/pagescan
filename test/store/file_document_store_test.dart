import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pagescan/core/model/corners.dart';
import 'package:pagescan/core/model/doc_page.dart';
import 'package:pagescan/core/model/page_outline.dart';
import 'package:pagescan/core/model/page_size_choice.dart';
import 'package:pagescan/core/model/scan_document.dart';
import 'package:pagescan/core/page_flattener.dart';
import 'package:pagescan/store/file_document_store.dart';

final _outline = PageOutline(Corners.inset());

void main() {
  late Directory root;
  late DateTime now;
  late FileDocumentStore store;

  FileDocumentStore open() => FileDocumentStore(root, clock: () => now);

  setUp(() async {
    root = await Directory.systemTemp.createTemp('store_test');
    now = DateTime.utc(2026, 11, 13, 9);
    store = open();
  });

  tearDown(() => root.delete(recursive: true));

  Future<String> touch(String path) async {
    await File(path).writeAsString('img');
    return path;
  }

  Future<DocPage> newPage(String docId, String pageId) async => DocPage(
    id: pageId,
    originalPath: await touch(store.newOriginalPath(docId)),
    flatPath: await touch(store.newFlatPath(docId)),
    outline: _outline,
  );

  Future<ScanDocument> withPages(int count) async {
    var d = await store.create(name: 'Receipts');
    for (var i = 0; i < count; i++) {
      d = d.insertPageAfter(i - 1, await newPage(d.id, 'p$i'));
    }
    return store.save(d);
  }

  bool exists(String? path) => File(path!).existsSync();

  String previewPathOf(String flatPath) => '$flatPath$flatPreviewSuffix';

  Directory folderOf(String id) => Directory('${root.path}/$id');

  test('create persists an empty auto-size document', () async {
    final d = await store.create(name: 'Scan');
    expect(
      (d.name, d.pageSize, d.pages.length, d.createdAt, d.updatedAt),
      ('Scan', const AutoPageSize(), 0, now, now),
    );
    expect((await store.get(d.id))?.name, 'Scan');
    expect(await store.get('missing'), isNull);
  });

  test('a new store on the same root sees the same documents', () async {
    final d = await withPages(2);
    final reopened = await open().get(d.id);
    expect(reopened?.toJson(), d.toJson());
  });

  test('list is newest first and save stamps updatedAt', () async {
    final a = await store.create(name: 'A');
    now = now.add(const Duration(minutes: 1));
    await store.create(name: 'B');
    now = now.add(const Duration(minutes: 1));
    final saved = await store.save(a.rename('A2'));
    expect(saved.updatedAt, now);
    expect([for (final d in await open().list()) d.name], ['A2', 'B']);
  });

  test('new paths are unique and inside the document folder', () async {
    final d = await store.create(name: 'Scan');
    final paths = {
      for (var i = 0; i < 20; i++) ...[
        store.newOriginalPath(d.id),
        store.newFlatPath(d.id),
      ],
    };
    expect(paths, hasLength(40));
    expect(paths.every((p) => p.startsWith('${folderOf(d.id).path}/')), true);
  });

  test('changes fires after create, save and delete', () async {
    var fired = 0;
    final sub = store.changes.listen((_) => fired++);
    final d = await store.create(name: 'Scan');
    await store.save(d);
    await store.delete(d.id);
    await pumpEventQueue();
    await sub.cancel();
    expect(fired, 3);
  });

  group('save deletes what the stored version no longer references', () {
    test('dropping originals deletes them and keeps flattened pages', () async {
      final d = await withPages(2);
      final saved = await store.save(d.dropOriginals());
      for (final p in d.pages) {
        expect((exists(p.originalPath), exists(p.flatPath)), (false, true));
      }
      expect(saved.pages.every((p) => p.originalPath == null), true);
    });

    test('retake deletes the replaced photo and flat page', () async {
      final d = await withPages(1);
      final old = d.pages.single;
      final retaken = await newPage(d.id, old.id);
      await store.save(d.replacePage(retaken));
      expect((exists(old.originalPath), exists(old.flatPath)), (false, false));
      expect(
        (exists(retaken.originalPath), exists(retaken.flatPath)),
        (true, true),
      );
    });

    test('page delete removes only that page\'s files', () async {
      final d = await withPages(2);
      await store.save(d.removePage('p0'));
      final [gone, kept] = d.pages;
      expect(
        (exists(gone.originalPath), exists(gone.flatPath)),
        (false, false),
      );
      expect((exists(kept.originalPath), exists(kept.flatPath)), (true, true));
    });

    test('reorder deletes nothing', () async {
      final d = await withPages(3);
      final moved = await store.save(d.movePage(0, 2));
      expect([for (final p in moved.pages) p.id], ['p1', 'p2', 'p0']);
      for (final p in d.pages) {
        expect((exists(p.originalPath), exists(p.flatPath)), (true, true));
      }
    });

    test('files outside the document folder are never deleted', () async {
      final outside = await touch('${root.path}/gallery.jpg');
      final d = await store.create(name: 'Scan');
      final page = DocPage(
        id: 'p',
        originalPath: outside,
        flatPath: await touch(store.newFlatPath(d.id)),
        outline: _outline,
      );
      final saved = await store.save(d.insertPageAfter(-1, page));
      await store.save(saved.dropOriginals());
      expect(exists(outside), true);
    });

    test(
      'a path escaping through .. never deletes another document\'s file',
      () async {
        final a = await withPages(1);
        final b = await store.create(name: 'B');
        final aFlat = a.pages.single.flatPath;
        final sneaky = DocPage(
          id: 'p',
          originalPath: null,
          flatPath:
              '${folderOf(b.id).path}/../${a.id}/${aFlat.split('/').last}',
          outline: _outline,
        );
        final saved = await store.save(b.insertPageAfter(-1, sneaky));
        await store.save(saved.removePage('p'));
        expect(exists(aFlat), true);
      },
    );

    test('a file two pages share survives removing one of them', () async {
      final d = await withPages(1);
      final shared = d.pages.single;
      final twin = DocPage(
        id: 'twin',
        originalPath: null,
        flatPath: shared.flatPath,
        outline: _outline,
      );
      final both = await store.save(d.insertPageAfter(0, twin));
      await store.save(both.removePage('twin'));
      expect(exists(shared.flatPath), true);
    });
  });

  test(
    'concurrent saves of one version: the first wins, the second is stale',
    () async {
      final d = await withPages(1);
      final first = await newPage(d.id, 'p0');
      final second = await newPage(d.id, 'p0');
      final saves = [
        store.save(d.replacePage(first)),
        store.save(d.replacePage(second)),
      ];
      await saves[0];
      await expectLater(saves[1], throwsStateError);
      expect((await store.get(d.id))!.pages.single.flatPath, first.flatPath);
      expect(
        (exists(d.pages.single.flatPath), exists(first.flatPath)),
        (false, true),
      );
    },
  );

  test('saves chained on the returned document all apply', () async {
    var d = await withPages(1);
    for (var i = 0; i < 3; i++) {
      now = now.add(const Duration(seconds: 1));
      d = await store.save(d.rename('v$i'));
    }
    expect((await open().get(d.id))?.name, 'v2');
  });

  test('saving a stale version fails loudly and deletes nothing', () async {
    final d = await withPages(1);
    now = now.add(const Duration(seconds: 1));
    await store.save(d.rename('newer'));
    expect(store.save(d.dropOriginals()), throwsStateError);
    await pumpEventQueue();
    expect(exists(d.pages.single.originalPath), true);
    expect((await store.get(d.id))?.name, 'newer');
  });

  test('delete removes the folder and the document', () async {
    final d = await withPages(1);
    await store.delete(d.id);
    expect(folderOf(d.id).existsSync(), false);
    expect(await store.get(d.id), isNull);
    expect(await store.list(), isEmpty);
  });

  test('saving a deleted document fails loudly', () async {
    final d = await store.create(name: 'Scan');
    await store.delete(d.id);
    expect(store.save(d), throwsStateError);
  });

  group('crash safety', () {
    test(
      'a leftover temp manifest leaves the last manifest readable',
      () async {
        final d = await withPages(1);
        await File(
          '${folderOf(d.id).path}/manifest.json.tmp',
        ).writeAsString('{"id": "half wri');
        expect((await open().get(d.id))?.toJson(), d.toJson());
      },
    );

    test('a folder without a manifest is not a document', () async {
      await Directory('${root.path}/2-0000abcd').create();
      final library = await open().load();
      expect((library.documents.length, library.unreadable), (0, 0));
    });
  });

  test('a manifest with invalid UTF-8 is unreadable, not fatal', () async {
    final good = await store.create(name: 'Good');
    final bad = await store.create(name: 'Bad');
    await File(
      '${folderOf(bad.id).path}/manifest.json',
    ).writeAsBytes([0xff, 0xfe, 0x00]);
    final library = await open().load();
    expect([for (final d in library.documents) d.id], [good.id]);
    expect(library.unreadable, 1);
    expect(await store.get(bad.id), isNull);
  });

  test(
    'a copied folder whose manifest names another id is unreadable',
    () async {
      final d = await store.create(name: 'Scan');
      final copy = await Directory('${root.path}/1-0000abcd').create();
      await File(
        '${folderOf(d.id).path}/manifest.json',
      ).copy('${copy.path}/manifest.json');
      final library = await open().load();
      expect((library.documents.length, library.unreadable), (1, 1));
    },
  );

  test('ids not made by create are rejected and touch nothing', () async {
    await store.create(name: 'Scan');
    for (final id in ['', '..', '../x', 'a/b']) {
      await expectLater(store.delete(id), throwsArgumentError, reason: id);
      expect(() => store.newFlatPath(id), throwsArgumentError, reason: id);
      expect(await store.get(id), isNull, reason: id);
    }
    expect(root.existsSync(), true);
    expect(await store.list(), hasLength(1));
  });

  test(
    'sweepOrphans keeps page files when the root is reached by another path',
    () async {
      final d = await withPages(1);
      final link = Link('${root.path}-link');
      await link.create(root.path);
      addTearDown(link.delete);
      final viaLink = FileDocumentStore(Directory(link.path), clock: () => now);
      expect(await viaLink.sweepOrphans(), 0);
      final kept = d.pages.single;
      expect((exists(kept.originalPath), exists(kept.flatPath)), (true, true));
    },
  );

  test(
    'dropping originals deletes them when the root is reached by another path',
    () async {
      final d = await withPages(1);
      final link = Link('${root.path}-link');
      await link.create(root.path);
      addTearDown(link.delete);
      final viaLink = FileDocumentStore(Directory(link.path), clock: () => now);
      await viaLink.save(d.dropOriginals());
      final page = d.pages.single;
      expect((exists(page.originalPath), exists(page.flatPath)), (false, true));
    },
  );

  test('folders not named like a document id are ignored', () async {
    await store.create(name: 'Scan');
    final photos = await Directory('${root.path}/photos').create();
    final photo = await touch('${photos.path}/cat.jpg');
    final foo = await Directory('${root.path}/foo').create();
    final fooDoc = (await store.create(name: 'Foo')).toJson()..['id'] = 'foo';
    await File('${foo.path}/manifest.json').writeAsString(jsonEncode(fooDoc));
    final library = await open().load();
    expect((library.documents.length, library.unreadable), (2, 0));
    expect(library.documents.any((d) => d.id == 'foo'), false);
    expect(await store.sweepOrphans(), 0);
    expect((exists(photo), foo.existsSync()), (true, true));
  });

  test('a corrupt manifest is skipped, counted and keeps its files', () async {
    final good = await store.create(name: 'Good');
    final bad = await withPages(1);
    await File(
      '${folderOf(bad.id).path}/manifest.json',
    ).writeAsString('not json');
    final library = await open().load();
    expect([for (final d in library.documents) d.id], [good.id]);
    expect(library.unreadable, 1);
    expect(await store.list(), hasLength(1));
    expect(await store.get(bad.id), isNull);
    expect(store.save(bad), throwsStateError);
    await store.sweepOrphans();
    expect(exists(bad.pages.single.flatPath), true);
    expect(
      File('${folderOf(bad.id).path}/manifest.json').readAsStringSync(),
      'not json',
    );
  });

  test(
    'sweepOrphans deletes unreferenced files and manifest-less folders',
    () async {
      final d = await withPages(1);
      final orphan = await touch(store.newOriginalPath(d.id));
      await File('${folderOf(d.id).path}/manifest.json.tmp').writeAsString('x');
      final crashed = await Directory('${root.path}/2-0000abcd').create();
      await touch('${crashed.path}/original-1.jpg');

      expect(await store.list(), hasLength(1), reason: 'list deletes nothing');
      expect(exists(orphan), true);

      expect(await open().sweepOrphans(), 3, reason: 'after a restart');
      expect((exists(orphan), crashed.existsSync()), (false, false));
      final kept = d.pages.single;
      expect((exists(kept.originalPath), exists(kept.flatPath)), (true, true));
      expect((await open().get(d.id))?.toJson(), d.toJson());
    },
  );

  test(
    'save returns the saved document when a dropped file will not delete',
    () async {
      final d = await store.create(name: 'Scan');
      final stuck = Directory(store.newFlatPath(d.id))..createSync();
      File('${stuck.path}/inside').writeAsStringSync('x');
      final page = DocPage(
        id: 'p',
        originalPath: null,
        flatPath: stuck.path,
        outline: _outline,
      );
      final withPage = await store.save(d.insertPageAfter(-1, page));
      final saved = await store.save(withPage.removePage('p'));
      expect(saved.pages, isEmpty);
      expect((await open().get(d.id))?.pages, isEmpty);
    },
  );

  test(
    'a manifest that cannot be read as a file is counted and kept',
    () async {
      final d = await withPages(1);
      final manifest = File('${folderOf(d.id).path}/manifest.json')
        ..deleteSync();
      Directory(manifest.path).createSync();
      final orphan = await touch(store.newOriginalPath(d.id));

      final library = await open().load();
      expect((library.documents.length, library.unreadable), (0, 1));
      expect(await store.sweepOrphans(), 0);
      final kept = d.pages.single;
      expect(
        (exists(kept.originalPath), exists(kept.flatPath), exists(orphan)),
        (true, true, true),
      );
    },
  );

  group('the log never prints a path', () {
    late List<String?> logged;

    setUp(() {
      logged = [];
      final print = debugPrint;
      debugPrint = (message, {wrapWidth}) => logged.add(message);
      addTearDown(() => debugPrint = print);
    });

    void expectTypeOnly() {
      expect(logged, hasLength(1));
      expect(logged.single, contains('FileSystemException'));
      expect(logged.single, isNot(contains(root.path)));
    }

    test('an unreadable manifest logs its error type only', () async {
      final d = await store.create(name: 'Scan');
      final manifest = File('${folderOf(d.id).path}/manifest.json')
        ..deleteSync();
      Directory(manifest.path).createSync();

      await open().load();

      expectTypeOnly();
    });

    test(
      'a dropped file that will not delete logs its error type only',
      () async {
        final d = await store.create(name: 'Scan');
        final stuck = Directory(store.newFlatPath(d.id))..createSync();
        File('${stuck.path}/inside').writeAsStringSync('x');
        final page = DocPage(
          id: 'p',
          originalPath: null,
          flatPath: stuck.path,
          outline: _outline,
        );
        final withPage = await store.save(d.insertPageAfter(-1, page));

        await store.save(withPage.removePage('p'));

        expectTypeOnly();
      },
    );
  });

  group('sweepOrphans never leaves its own folder', () {
    late Directory outside;

    setUp(() async {
      outside = await Directory.systemTemp.createTemp('store_outside');
      await touch('${outside.path}/keep.jpg');
    });

    tearDown(() => outside.delete(recursive: true));

    test('a link inside a document folder is removed, not followed', () async {
      final d = await withPages(1);
      final link = Link('${folderOf(d.id).path}/photos');
      await link.create(outside.path);
      final junk = Directory('${folderOf(d.id).path}/junk')..createSync();
      await Link('${junk.path}/deeper').create(outside.path);
      expect(await store.sweepOrphans(), 2);
      expect((link.existsSync(), junk.existsSync()), (false, false));
      expect(exists('${outside.path}/keep.jpg'), true);
    });

    test('a link named like a document id is not swept', () async {
      final link = Link('${root.path}/3-0000abcd');
      await link.create(outside.path);
      expect(await store.sweepOrphans(), 0);
      expect(exists('${outside.path}/keep.jpg'), true);
      expect(link.existsSync(), true);
    });

    test('loose files in the root are not swept', () async {
      await store.create(name: 'Scan');
      final loose = await touch('${root.path}/1-0000abcd');
      expect(await store.sweepOrphans(), 0);
      expect(exists(loose), true);
    });
  });

  test('sweepOrphans keeps every file of a many-page document', () async {
    final d = await withPages(4);
    final dropped = await store.save((await withPages(2)).dropOriginals());
    expect(await store.sweepOrphans(), 0);
    for (final p in [...d.pages, ...dropped.pages]) {
      if (p.originalPath != null) expect(exists(p.originalPath), true);
      expect(exists(p.flatPath), true);
    }
  });

  test('sweepOrphans keeps the preview of a kept flat page only', () async {
    final d = await withPages(2);
    final [kept, dropped] = d.pages;
    final keptPreview = await touch(previewPathOf(kept.flatPath));
    final droppedPreview = await touch(previewPathOf(dropped.flatPath));
    await store.save(d.removePage(dropped.id));
    await store.sweepOrphans();
    expect((exists(keptPreview), exists(droppedPreview)), (true, false));
  });

  test('a sweep between writing a page and saving it loses nothing', () async {
    final d = await store.create(name: 'Scan');
    final original = await touch(store.newOriginalPath(d.id));
    final flat = await touch(store.newFlatPath(d.id));
    final preview = await touch(previewPathOf(flat));
    final writing = await touch('$flat.tmp');
    expect(await store.sweepOrphans(), 0);
    final page = DocPage(
      id: 'p',
      originalPath: original,
      flatPath: flat,
      outline: _outline,
    );
    await store.save(d.insertPageAfter(-1, page));
    expect(
      [exists(original), exists(flat), exists(preview), exists(writing)],
      [true, true, true, true],
    );
    expect((await open().get(d.id))?.pages.single.flatPath, flat);
  });

  test(
    'a save of other edits does not expose a page still being written',
    () async {
      final d = await store.create(name: 'Scan');
      final flat = await touch(store.newFlatPath(d.id));
      await store.save(d.rename('Renamed'));
      expect(await store.sweepOrphans(), 0);
      expect(exists(flat), true);
    },
  );

  test(
    'a page written while a sweep runs survives it, at every event turn',
    () async {
      for (var turns = 0; turns < 60; turns++) {
        final d = await store.create(name: 'Scan');
        final sweep = store.sweepOrphans();
        for (var i = 0; i < turns; i++) {
          await Future<void>.delayed(Duration.zero);
        }
        final page = await newPage(d.id, 'p');
        final save = store.save(d.insertPageAfter(-1, page));
        await Future.wait([sweep, save]);
        expect(
          (exists(page.originalPath), exists(page.flatPath)),
          (true, true),
          reason: 'after $turns turns',
        );
        expect((await open().get(d.id))?.pages.single.flatPath, page.flatPath);
        await store.delete(d.id);
      }
    },
  );
}
