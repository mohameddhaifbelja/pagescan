import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pagescan/app/page_edit_page.dart';
import 'package:pagescan/core/model/scan_document.dart';
import 'package:pagescan/ui/camera/camera_screen.dart';
import 'package:pagescan/ui/export/export_done_screen.dart';
import 'package:pagescan/ui/library/library_screen.dart';
import 'package:pagescan/ui/workspace/page_tools.dart';
import 'package:pagescan/ui/workspace/workspace_screen.dart';

import '../ui/workspace/finders.dart';
import 'app_fakes.dart';
import 'app_harness.dart';

void main() {
  late Directory dir;
  late TempStore store;
  late AppHarness h;

  setUp(() {
    dir = Directory.systemTemp.createTempSync('app_leave');
    store = TempStore(dir);
    h = AppHarness(dir, store: store);
  });
  tearDown(() => dir.deleteSync(recursive: true));

  /// Opens a stored two-page document from the library.
  Future<ScanDocument> open(WidgetTester tester) async {
    final doc = await h.seed('Rent contract', ['a', 'b']);
    await h.pump(tester);
    await h.tapText(tester, 'Rent contract');
    expect(find.byType(WorkspaceScreen), findsOneWidget);
    return doc;
  }

  List<String?> originals(ScanDocument d) => [
    for (final p in d.pages) p.originalPath,
  ];

  /// The stored [doc] lost its original photos, through the store's save, and kept its pages.
  Future<void> expectDropped(ScanDocument doc) async {
    final now = (await store.get(doc.id))!;
    expect(originals(now), everyElement(isNull));
    expect(store.deletedPaths, unorderedEquals(originals(doc)));
    expect(
      [for (final p in now.pages) p.flatPath],
      [for (final p in doc.pages) p.flatPath],
    );
  }

  Future<void> exportAndShare(WidgetTester tester) async {
    await h.tapText(tester, 'Review and export');
    await h.tapText(tester, 'Share PDF');
    expect(find.byType(ExportDoneScreen), findsOneWidget);
  }

  testWidgets('system back to the library drops the originals', (tester) async {
    final doc = await open(tester);
    await h.back(tester);
    expect(find.byType(LibraryScreen), findsOneWidget);
    await expectDropped(doc);
  });

  testWidgets('a failed drop is logged and the library still shows', (
    tester,
  ) async {
    final doc = await open(tester);
    final log = <String>[];
    final saved = debugPrint;
    debugPrint = (message, {wrapWidth}) => log.add(message!);
    store.staleSaves = 3;

    await h.back(tester);
    debugPrint = saved;

    expect(find.byType(LibraryScreen), findsOneWidget);
    expect(tester.takeException(), isNull);
    expect(originals((await store.get(doc.id))!), originals(doc));
    expect(log, ['Dropping original photos failed: StateError']);
  });

  testWidgets('the back arrow to the library drops the originals', (
    tester,
  ) async {
    final doc = await open(tester);
    await h.tapLabel(tester, 'Back to library');
    expect(find.byType(LibraryScreen), findsOneWidget);
    await expectDropped(doc);
  });

  testWidgets('Back to your scans after an export drops the originals', (
    tester,
  ) async {
    final doc = await open(tester);
    await exportAndShare(tester);
    await h.tapText(tester, 'Back to your scans');
    expect(find.byType(LibraryScreen), findsOneWidget);
    await expectDropped(doc);
  });

  testWidgets('Scan something else after an export drops the originals', (
    tester,
  ) async {
    final doc = await open(tester);
    await exportAndShare(tester);
    await h.tapText(tester, 'Scan something else');
    expect(find.byType(CameraScreen), findsOneWidget);
    await expectDropped(doc);
  });

  testWidgets('camera, corners and review keep the originals', (tester) async {
    final doc = await open(tester);
    await tester.runAsync(() => precache(doc.pages.first.originalPath!));

    await h.tap(tester, tile('a'));
    await h.tapText(tester, 'Add after');
    expect(find.byType(CameraScreen), findsOneWidget);
    await h.back(tester);
    await h.tapText(tester, 'Corners');
    expect(find.byType(PageEditPage), findsOneWidget);
    await h.back(tester);
    await h.tapText(tester, 'Review and export');
    await h.back(tester);

    expect(find.byType(WorkspaceScreen), findsOneWidget);
    expect(originals((await store.get(doc.id))!), originals(doc));
    expect(store.deletedPaths, isEmpty);
  });

  testWidgets('only a page added in this visit can redo its corners', (
    tester,
  ) async {
    final doc = await open(tester);
    await h.back(tester);
    await h.tapText(tester, 'Rent contract');

    await h.tap(tester, tile('a'));
    await tester.tap(find.text('Corners'));
    await tester.pump(const Duration(seconds: 1));
    expect(find.text(cornersUnavailable), findsOneWidget);
    expect(find.byType(PageEditPage), findsNothing);
    await tester.pumpAndSettle(const Duration(seconds: 2));

    await h.nextShot(tester, 'shot');
    await h.tapText(tester, 'Add after');
    await h.shoot(tester);
    await h.tapText(tester, 'Flatten page');
    final added = (await store.get(doc.id))!.pages[1];
    await tester.runAsync(() => precache(added.originalPath!));
    await tapPage(tester, added.id);
    await tester.pumpAndSettle();
    await h.tapText(tester, 'Corners');
    expect(find.text('Adjust page 2'), findsOneWidget);
  });
}
