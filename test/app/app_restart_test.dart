import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pagescan/app/page_saver.dart';
import 'package:pagescan/store/file_document_store.dart';
import 'package:pagescan/ui/editor/outline_editor_screen.dart';
import 'package:pagescan/ui/workspace/workspace_screen.dart';

import 'app_harness.dart';

void main() {
  late Directory dir;

  setUp(() => dir = Directory.systemTemp.createTempSync('app_restart'));
  tearDown(() => dir.deleteSync(recursive: true));

  /// Lets the store's real file IO run between frames until [shown] is on screen; the machine may be busy.
  Future<void> until(WidgetTester tester, Finder shown) async {
    for (var i = 0; i < 300 && shown.evaluate().isEmpty; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
      await tester.pump(const Duration(milliseconds: 100));
    }
    await tester.pump(const Duration(seconds: 1));
    expect(shown, findsWidgets);
  }

  testWidgets('a scan survives a restart on the same folder', (tester) async {
    final root = Directory('${dir.path}/documents');
    final before = AppHarness(dir, store: FileDocumentStore(root));
    await before.pump(tester, settle: false);
    await until(tester, find.text('Scan a page'));
    await before.nextShot(tester, 'shot');
    await tester.tap(find.text('Scan a page').last);
    await until(tester, find.bySemanticsLabel('Take photo'));
    await tester.tap(find.bySemanticsLabel('Take photo'));
    await until(tester, find.byType(OutlineEditorScreen));
    await tester.tap(find.text('Flatten page'));
    await until(tester, find.byType(WorkspaceScreen));

    await tester.pumpWidget(const SizedBox());
    final store = FileDocumentStore(root);
    await AppHarness(dir, store: store).pump(tester, settle: false);
    await until(tester, find.text(scanName(DateTime.now())));

    final docs = (await tester.runAsync(store.list))!;
    final page = docs.single.pages.single;
    expect(File(page.flatPath).existsSync(), isTrue);
    expect(File(page.originalPath!).existsSync(), isTrue);
  });
}
