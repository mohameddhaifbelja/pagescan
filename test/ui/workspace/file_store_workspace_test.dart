import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pagescan/core/model/corners.dart';
import 'package:pagescan/core/model/doc_page.dart';
import 'package:pagescan/core/model/page_outline.dart';
import 'package:pagescan/core/model/scan_document.dart';
import 'package:pagescan/core/model/scan_filter.dart';
import 'package:pagescan/store/file_document_store.dart';
import 'package:pagescan/ui/theme/app_theme.dart';
import 'package:pagescan/ui/workspace/workspace_screen.dart';

import 'fakes.dart';
import 'workspace_harness.dart';

/// Settle rounds to wait for real disk IO: about 30 s on a busy machine, ended early once the files are there.
const _diskRounds = 400;

void main() {
  late Directory root;

  setUp(() => root = Directory.systemTemp.createTempSync('workspace_files'));
  tearDown(() => root.deleteSync(recursive: true));

  /// Lets the store's real file IO run, then rebuilds.
  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 4; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(Duration(milliseconds: 20)),
      );
      await tester.pump();
    }
  }

  Future<(FileDocumentStore, ScanDocument)> seed(WidgetTester tester) async {
    final store = FileDocumentStore(root);
    final document = (await tester.runAsync(() async {
      final created = await store.create(name: 'Rent contract');
      DocPage page(String id) {
        final original = store.newOriginalPath(created.id);
        final flat = store.newFlatPath(created.id);
        writePng(original);
        writePng(flat);
        return DocPage(
          id: id,
          originalPath: original,
          flatPath: flat,
          outline: PageOutline(Corners.inset()),
        );
      }

      var withPages = created;
      for (final id in ['a', 'b', 'c']) {
        withPages = withPages.insertPageAfter(
          withPages.pages.length - 1,
          page(id),
        );
      }
      return store.save(withPages);
    }))!;
    return (store, document);
  }

  Future<void> show(
    WidgetTester tester,
    FileDocumentStore store,
    String id,
  ) async {
    tester.view
      ..physicalSize = const Size(390, 844)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: WorkspaceScreen(
          store: store,
          flattener: WritingFlattener(),
          previewDirectory: Directory('${root.path}/previews'),
          documentId: id,
          onBack: () {},
          onAddPage: (_) {},
          onRetake: (_) {},
          onRedoCorners: (_) {},
          onReviewExport: () {},
        ),
      ),
    );
    final loading = find.byType(CircularProgressIndicator);
    for (var round = 0; round < _diskRounds; round++) {
      await settle(tester);
      if (loading.evaluate().isEmpty) break;
    }
    expect(loading, findsNothing);
  }

  testWidgets('edits made in the workspace are on disk for the next launch', (
    tester,
  ) async {
    final (store, seeded) = await seed(tester);
    await show(tester, store, seeded.id);

    await tester.tap(tile('a'));
    await tester.pump();
    await pickStyle(tester, 'Enhance');
    await settle(tester);
    await tester.tap(find.text('Turn right'));
    await settle(tester);

    await tester.tap(tile('c'));
    await tester.pump();
    await tester.tap(find.text('Turn right'));
    final previewsOfC = Directory('${root.path}/previews/c');
    Future<int?> storedTurnsOfC() async {
      final stored = await tester.runAsync(
        () => FileDocumentStore(root).get(seeded.id),
      );
      return stored!.pages.last.quarterTurns;
    }

    for (var round = 0; round < _diskRounds; round++) {
      await settle(tester);
      if (previewsOfC.existsSync() && await storedTurnsOfC() == 1) break;
    }
    expect(previewsOfC.existsSync(), isTrue);
    expect(await storedTurnsOfC(), 1);
    await tester.tap(find.text('Delete'));
    for (var round = 0; round < 10; round++) {
      await settle(tester);
    }
    final c = seeded.pages[2];
    expect(File(c.flatPath).existsSync(), isTrue);
    final duringUndo = await tester.runAsync<ScanDocument?>(
      () => FileDocumentStore(root).get(seeded.id),
    );
    expect(duringUndo!.pages, hasLength(3));

    await outlastUndo(tester);
    late ScanDocument reopened;
    for (var round = 0; round < _diskRounds; round++) {
      await settle(tester);
      reopened = (await tester.runAsync<ScanDocument?>(
        () => FileDocumentStore(root).get(seeded.id),
      ))!;
      final filesGone = ![
        c.flatPath,
        c.originalPath!,
      ].any((path) => File(path).existsSync());
      final previewsGone = !previewsOfC.existsSync();
      if (reopened.pages.length < 3 && filesGone && previewsGone) break;
    }
    expect([for (final p in reopened.pages) p.id], ['a', 'b']);
    expect(reopened.filter, ScanFilter.enhance);
    expect(reopened.pages.map((p) => p.filter), [
      ScanFilter.enhance,
      ScanFilter.enhance,
    ]);
    expect(reopened.pages.first.quarterTurns, 1);
    expect(File(c.flatPath).existsSync(), isFalse);
    expect(File(c.originalPath!).existsSync(), isFalse);
    expect(previewsOfC.existsSync(), isFalse);
    expect(find.text('2 pages · saved a moment ago'), findsOneWidget);
  });
}
