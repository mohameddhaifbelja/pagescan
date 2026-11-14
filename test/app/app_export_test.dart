import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:pagescan/ui/camera/camera_screen.dart';
import 'package:pagescan/ui/export/export_done_screen.dart';
import 'package:pagescan/ui/export/review_export_screen.dart';
import 'package:pagescan/ui/library/library_screen.dart';
import 'package:pagescan/ui/workspace/workspace_screen.dart';

import '../ui/workspace/finders.dart';
import 'app_harness.dart';

void main() {
  late Directory dir;
  late AppHarness h;

  setUp(() {
    dir = Directory.systemTemp.createTempSync('app_export');
    h = AppHarness(dir);
  });
  tearDown(() => dir.deleteSync(recursive: true));

  /// Scans one page from the library, then shares the document from review.
  Future<void> scanAndShare(WidgetTester tester) async {
    await h.pump(tester);
    await h.nextShot(tester, 'shot');
    await h.tapText(tester, 'Scan a page');
    await h.shoot(tester);
    await h.tapText(tester, 'Flatten page');
    await h.tapText(tester, 'Review and export');
    expect(find.byType(ReviewExportScreen), findsOneWidget);
    await h.tapText(tester, 'Share PDF');
  }

  testWidgets('library to camera, editor, workspace, export, done, library', (
    tester,
  ) async {
    await scanAndShare(tester);

    expect(find.byType(ExportDoneScreen), findsOneWidget);
    expect(h.sharer.shared, hasLength(1));
    expect(h.routes.depth, 3, reason: 'library, workspace, done');

    await h.tapText(tester, 'Back to your scans');
    expect(find.byType(LibraryScreen), findsOneWidget);
    expect(h.routes.depth, 1);
    expect((await h.store.list()).single.pages, hasLength(1));
  });

  testWidgets('share again shares the same files and stays', (tester) async {
    await scanAndShare(tester);

    await h.tapText(tester, 'Share again');

    expect(h.sharer.shared, hasLength(2));
    expect(find.byType(ExportDoneScreen), findsOneWidget);
  });

  testWidgets('scan something else opens the camera over the library', (
    tester,
  ) async {
    await scanAndShare(tester);

    await h.tapText(tester, 'Scan something else');

    expect(find.byType(CameraScreen), findsOneWidget);
    expect(h.routes.depth, 2);
    await h.back(tester);
    expect(find.byType(LibraryScreen), findsOneWidget);
  });

  testWidgets('back from review and from done each pop one route', (
    tester,
  ) async {
    await h.seed('Rent contract', ['a']);
    await h.pump(tester);
    await h.tapText(tester, 'Rent contract');
    await h.tapText(tester, 'Review and export');

    await h.back(tester);
    expect(find.byType(WorkspaceScreen), findsOneWidget);
    expect(h.routes.depth, 2);

    await h.tapText(tester, 'Review and export');
    await h.tapText(tester, 'Share PDF');
    await h.back(tester);
    expect(find.byType(WorkspaceScreen), findsOneWidget);
    expect(h.routes.depth, 2);
  });

  testWidgets(
    'two quick backs while a removal saves leave only the workspace',
    (tester) async {
      final doc = await h.seed('Rent contract', ['a', 'b']);
      await h.pump(tester);
      await h.tapText(tester, 'Rent contract');
      await h.tap(tester, tile('a'));
      await h.tapText(tester, 'Delete');

      await tester.binding.handlePopRoute();
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();

      expect(find.byType(LibraryScreen), findsOneWidget);
      expect(h.routes.depth, 1);
      expect(await h.pageIds(doc.id), ['b']);
    },
  );
}
