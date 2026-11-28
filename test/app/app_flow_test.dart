import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:pagescan/core/model/scan_document.dart';
import 'package:pagescan/ui/camera/camera_screen.dart';
import 'package:pagescan/ui/editor/outline_editor_screen.dart';
import 'package:pagescan/ui/library/library_screen.dart';
import 'package:pagescan/ui/workspace/workspace_screen.dart';

import '../ui/workspace/finders.dart';
import 'app_harness.dart';

void main() {
  late Directory dir;
  late AppHarness h;

  setUp(() {
    dir = Directory.systemTemp.createTempSync('app_flow');
    h = AppHarness(dir);
  });
  tearDown(() => dir.deleteSync(recursive: true));

  Future<ScanDocument> only() async => (await h.store.list()).single;

  Future<void> openWorkspace(WidgetTester tester, String name) async {
    await h.pump(tester);
    await h.tapText(tester, name);
    expect(find.byType(WorkspaceScreen), findsOneWidget);
  }

  testWidgets('a first scan goes camera, editor, then its new workspace', (
    tester,
  ) async {
    await h.pump(tester);
    final shot = await h.nextShot(tester, 'shot');

    await h.tapText(tester, 'Scan a page');
    expect(find.byType(CameraScreen), findsOneWidget);
    await h.shoot(tester);
    expect(find.text('Adjust page 1'), findsOneWidget);
    await h.tapText(tester, 'Flatten page');

    expect(find.byType(WorkspaceScreen), findsOneWidget);
    expect(h.routes.depth, 2, reason: 'library under the workspace');
    final doc = await only();
    expect(doc.pages, hasLength(1));
    expect(File(shot).existsSync(), isFalse, reason: 'moved into the store');
    expect(File(doc.pages.single.originalPath!).existsSync(), isTrue);

    await h.back(tester);
    expect(find.byType(LibraryScreen), findsOneWidget);
    expect(h.routes.depth, 1);
  });

  testWidgets('an imported photo goes to the editor, then its workspace', (
    tester,
  ) async {
    await h.pump(tester);
    final picked = await h.photo(tester, 'picked');
    h.importer.next = () => picked;

    await h.tapText(tester, 'Or import a photo from your gallery');
    expect(find.byType(OutlineEditorScreen), findsOneWidget);
    await h.tapText(tester, 'Flatten page');

    expect(find.byType(WorkspaceScreen), findsOneWidget);
    expect((await only()).pages, hasLength(1));
  });

  testWidgets('system back on the camera closes it and drops its photos', (
    tester,
  ) async {
    await h.pump(tester);
    final shot = await h.nextShot(tester, 'shot');
    await h.tapText(tester, 'Scan a page');
    await h.tap(tester, find.text('Many pages').last);
    await h.shoot(tester);

    await h.back(tester);
    await h.tapText(tester, 'Discard');

    expect(find.byType(LibraryScreen), findsOneWidget);
    expect(h.routes.pops, 2, reason: 'the question, then the camera');
    expect(File(shot).existsSync(), isFalse);
    expect(await h.store.list(), isEmpty);
  });

  testWidgets('back from the editor pops only the editor', (tester) async {
    await h.seed('Rent contract', ['a']);
    await openWorkspace(tester, 'Rent contract');
    final shot = await h.nextShot(tester, 'shot');
    await tapInList(tester, addTile);
    await tester.pumpAndSettle();
    await h.shoot(tester);

    await h.back(tester);

    expect(find.byType(WorkspaceScreen), findsOneWidget);
    expect(h.routes.depth, 2);
    expect(File(shot).existsSync(), isFalse);
  });

  testWidgets('retake from the editor swaps the photo and keeps the rest', (
    tester,
  ) async {
    await h.pump(tester);
    final first = await h.nextShot(tester, 'first');
    await h.tapText(tester, 'Scan a page');
    await h.shoot(tester);
    final second = await h.nextShot(tester, 'second');

    await h.tapText(tester, 'Retake');
    expect(find.byType(CameraScreen), findsOneWidget);
    await h.shoot(tester);
    await h.tapText(tester, 'Flatten page');

    expect(File(first).existsSync(), isFalse);
    expect(h.flattener.flattened.single.source, second);
    expect(h.routes.depth, 2);
    expect(find.byType(WorkspaceScreen), findsOneWidget);
  });
}
