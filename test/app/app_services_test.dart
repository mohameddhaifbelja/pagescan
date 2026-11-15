import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pagescan/app/app_services.dart';
import 'package:pagescan/core/model/scan_document.dart';
import 'package:pagescan/core/model/page_outline.dart';
import 'package:pagescan/core/model/doc_page.dart';
import 'package:pagescan/core/model/corners.dart';
import 'package:pagescan/store/file_document_store.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';

/// Support and cache folders under one temp folder.
class _Folders extends PathProviderPlatform {
  _Folders(this.dir);

  final Directory dir;

  @override
  Future<String?> getApplicationSupportPath() async => '${dir.path}/support';

  @override
  Future<String?> getApplicationCachePath() async => '${dir.path}/cache';
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory dir;
  late Directory documents;

  setUp(() {
    dir = Directory.systemTemp.createTempSync('app_services');
    PathProviderPlatform.instance = _Folders(dir);
    documents = Directory('${dir.path}/support/documents')
      ..createSync(recursive: true);
  });
  tearDown(() async {
    await Process.run('chmod', ['-R', 'u+rwx', dir.path]);
    dir.deleteSync(recursive: true);
  });

  File write(String path) => File('${dir.path}/$path')
    ..createSync(recursive: true)
    ..writeAsStringSync('x');

  test('opens the stored scans and clears what nothing uses', () async {
    final kept = await FileDocumentStore(documents).create(name: 'Kept');
    final orphan = write('support/documents/${kept.id}/flat-orphan.jpg');
    final stray = write('support/documents/notes.txt');
    write('support/photos/old.jpg');
    write('support/pages/old.jpg');

    final services = await AppServices.open();

    expect((await services.store.list()).single.name, 'Kept');
    expect(orphan.existsSync(), isFalse);
    expect(stray.existsSync(), isTrue);
    expect(Directory('${dir.path}/support/photos').existsSync(), isFalse);
    expect(Directory('${dir.path}/support/pages').existsSync(), isFalse);
    expect(services.workspacePreviews.path, '${dir.path}/cache/previews');
    expect(services.exportPreviews.path, '${dir.path}/cache/export-previews');
    expect(services.workspacePreviews.existsSync(), isTrue);
    expect(services.exportPreviews.existsSync(), isTrue);
    expect(services.libraryPreviews.path, '${dir.path}/cache/library-previews');
    expect(services.libraryPreviews.existsSync(), isTrue);
  });

  test('original photos left in a document are dropped at start', () async {
    final store = FileDocumentStore(documents);
    final d = await store.create(name: 'Left open');
    final original = File(store.newOriginalPath(d.id))..writeAsStringSync('x');
    final flat = File(store.newFlatPath(d.id))..writeAsStringSync('x');
    await store.save(
      d.insertPageAfter(
        -1,
        DocPage(
          id: 'p',
          originalPath: original.path,
          flatPath: flat.path,
          outline: PageOutline(Corners.inset()),
        ),
      ),
    );

    final services = await AppServices.open();

    final page = (await services.store.get(d.id))!.pages.single;
    expect(page.originalPath, isNull);
    expect((original.existsSync(), flat.existsSync()), (false, true));
  });

  test('a sweep that fails is logged without paths and opens', () async {
    final kept = await FileDocumentStore(documents).create(name: 'Kept');
    final folder = '${documents.path}/${kept.id}';
    write('support/documents/${kept.id}/flat-orphan.jpg');
    await Process.run('chmod', ['555', folder]);
    final logged = <String?>[];
    final original = debugPrint;
    debugPrint = (m, {wrapWidth}) => logged.add(m);

    final services = await AppServices.open();

    debugPrint = original;
    expect((await services.store.list()).single.name, 'Kept');
    expect(File('$folder/flat-orphan.jpg').existsSync(), isTrue);
    expect(logged, hasLength(1));
    expect(logged.single, contains('(errno 13)'));
    expect(logged.single, isNot(contains(dir.path)));
  });

  test('an old photo that cannot be deleted still opens the scans', () async {
    write('support/photos/old.jpg');
    await Process.run('chmod', ['555', '${dir.path}/support/photos']);

    final services = await AppServices.open();

    expect(await services.store.list(), isEmpty);
  });

  Future<ScanDocument> withPage(String pageId) async {
    final store = FileDocumentStore(documents);
    final doc = await store.create(name: 'Kept');
    final flat = write('support/documents/${doc.id}/flat-$pageId.jpg');
    return store.save(
      doc.insertPageAfter(
        -1,
        DocPage(
          id: pageId,
          originalPath: null,
          flatPath: flat.path,
          outline: PageOutline(Corners.inset()),
        ),
      ),
    );
  }

  test('previews of pages no document leads with are cleared', () async {
    await withPage('first');
    final gone = write('cache/library-previews/gone/preview.jpg');
    final kept = write('cache/library-previews/first/preview.jpg');
    final outside = write('cache/notes.txt');

    final services = await AppServices.open();

    expect(gone.existsSync(), isFalse);
    expect(
      Directory('${services.libraryPreviews.path}/gone').existsSync(),
      isFalse,
    );
    expect(kept.existsSync(), isTrue);
    expect(outside.existsSync(), isTrue);
  });

  test('a link among the previews never reaches what it points to', () async {
    final target = write('support/keep/photo.jpg');
    Directory('${dir.path}/cache/library-previews').createSync(recursive: true);
    Link(
      '${dir.path}/cache/library-previews/gone',
    ).createSync('${dir.path}/support/keep');

    await AppServices.open();

    expect(target.existsSync(), isTrue);
  });

  test('previews that cannot be cleared still open the scans', () async {
    write('cache/library-previews/gone/preview.jpg');
    final folder = '${dir.path}/cache/library-previews';
    await Process.run('chmod', ['555', folder]);
    final logged = <String?>[];
    final printer = debugPrint;
    late final AppServices services;
    try {
      debugPrint = (m, {wrapWidth}) => logged.add(m);
      services = await AppServices.open();
    } finally {
      debugPrint = printer;
    }

    expect(await services.store.list(), isEmpty);
    expect(Directory('$folder/gone').existsSync(), isTrue);
    expect(logged, hasLength(1));
    expect(logged.single, contains('(errno 13)'));
    expect(logged.single, isNot(contains(dir.path)));
  });

  test('a previews folder that is a link is left alone', () async {
    final victim = Directory('${dir.path}/support/outside/victimdir')
      ..createSync(recursive: true);
    write('support/outside/victimdir/photo.jpg');
    Directory('${dir.path}/cache').createSync();
    Link(
      '${dir.path}/cache/library-previews',
    ).createSync('${dir.path}/support/outside');

    final services = await AppServices.open();

    expect(victim.existsSync(), isTrue);
    expect(services.libraryPreviews.path, '${dir.path}/cache/library-previews');
  });

  test('a preview folder that cannot be removed spares the others', () async {
    for (final n in ['a', 'b', 'c']) {
      write('cache/library-previews/$n/preview.jpg');
    }
    final previews = Directory('${dir.path}/cache/library-previews');
    // The one listed first, so the others come after its failure.
    final stuck = previews.listSync().first.path;
    await Process.run('chmod', ['555', stuck]);
    final logged = <String?>[];
    final printer = debugPrint;
    try {
      debugPrint = (m, {wrapWidth}) => logged.add(m);
      await AppServices.open();
    } finally {
      debugPrint = printer;
    }

    expect([for (final e in previews.listSync()) e.path], [stuck]);
    expect(logged, hasLength(1));
    expect(logged.single, contains('(errno 13)'));
    expect(logged.single, isNot(contains(dir.path)));
  });

  test('the preview of a page no longer first is cleared', () async {
    final doc = await withPage('second');
    final store = FileDocumentStore(documents);
    final flat = write('support/documents/${doc.id}/flat-first.jpg');
    await store.save(
      doc.insertPageAfter(
        -1,
        DocPage(
          id: 'first',
          originalPath: null,
          flatPath: flat.path,
          outline: PageOutline(Corners.inset()),
        ),
      ),
    );
    final first = write('cache/library-previews/first/preview.jpg');
    final second = write('cache/library-previews/second/preview.jpg');

    await AppServices.open();

    expect(first.existsSync(), isTrue);
    expect(second.existsSync(), isFalse);
  });
}
