import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pagescan/app/app_services.dart';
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
    expect(logged.single, isNot(contains(dir.path)));
  });

  test('an old photo that cannot be deleted still opens the scans', () async {
    write('support/photos/old.jpg');
    await Process.run('chmod', ['555', '${dir.path}/support/photos']);

    final services = await AppServices.open();

    expect(await services.store.list(), isEmpty);
  });
}
