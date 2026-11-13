import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:pagescan/core/model/scan_document.dart';
import 'package:pagescan/core/model/scan_filter.dart';

import 'package:pagescan/ui/workspace/workspace_header.dart';
import 'package:pagescan/ui/workspace/workspace_screen.dart';

import 'checking_store.dart';
import 'fakes.dart';
import 'workspace_harness.dart';

void main() {
  late Harness h;

  setUp(() {
    h = Harness(Directory.systemTemp.createTempSync('workspace_test'));
  });

  tearDown(() => h.dir.deleteSync(recursive: true));

  testWidgets('shows the name, page count, draft pill and numbered pages', (
    tester,
  ) async {
    await h.pump(tester, ['a', 'b', 'c']);

    expect(find.text('Rent contract'), findsOneWidget);
    expect(find.text('3 pages · saved a moment ago'), findsOneWidget);
    expect(find.text('Draft'), findsOneWidget);
    for (final n in ['1', '2', '3']) {
      expect(find.text(n), findsOneWidget);
    }
    expect(addTile, findsOneWidget);
    expect(
      find.text(
        'Hold and drag to reorder. A new page lands after the selected one.',
      ),
      findsOneWidget,
    );
  });

  testWidgets('tapping a page selects it, tapping again deselects it', (
    tester,
  ) async {
    await h.pump(tester, ['a', 'b']);
    expect(find.text('Turn left'), findsNothing);
    expect(
      find.text('Tap a page to filter, turn, retake or delete it.'),
      findsOneWidget,
    );

    await tester.tap(tile('b'));
    await tester.pump();
    expect(find.text('2 selected'), findsOneWidget);
    expect(find.text('Turn left'), findsOneWidget);
    expect(find.text('Original'), findsOneWidget);

    await tester.tap(tile('b'));
    await tester.pump();
    expect(find.text('2 selected'), findsNothing);
    expect(find.text('Turn left'), findsNothing);
  });

  testWidgets('a filter change is saved and the preview is rendered with it', (
    tester,
  ) async {
    await h.pump(tester, ['a', 'b']);
    await tester.tap(tile('b'));
    await tester.pump();

    await tester.tap(find.text('B&W'));
    await tester.pump();

    expect((await h.stored()).pages[1].filter, ScanFilter.blackWhite);
    final render = h.flattener.renders.last;
    expect(render.filter, ScanFilter.blackWhite);
    expect(render.flatPath, (await h.stored()).pages[1].flatPath);
    await tester.pump();
    expect(
      shownPath(tester, 'b'),
      render.outputPath.replaceFirst('.part.jpg', '.jpg'),
    );
  });

  testWidgets('turn left and turn right are saved', (tester) async {
    await h.pump(tester, ['a']);
    await tester.tap(tile('a'));
    await tester.pump();

    await tester.tap(find.text('Turn left'));
    await tester.pump();
    expect((await h.stored()).pages[0].quarterTurns, 3);

    await tester.tap(find.text('Turn right'));
    await tester.tap(find.text('Turn right'));
    await tester.pump();
    expect((await h.stored()).pages[0].quarterTurns, 1);
  });

  testWidgets('corners, retake, add and review call back with the right page', (
    tester,
  ) async {
    await h.pump(tester, ['a', 'b', 'c']);

    await tester.tap(addTile);
    await tester.tap(tile('b'));
    await tester.pump();
    await tester.tap(addTile);
    await tester.tap(find.text('Corners'));
    await tester.tap(find.text('Retake'));
    await tester.tap(find.text('Review and export'));

    expect(h.calls, ['add 2', 'add 1', 'corners b', 'retake b', 'export']);
  });

  testWidgets('corners are disabled with an explanation on a finished document', (
    tester,
  ) async {
    await h.pump(tester, ['a'], status: DocumentStatus.finished);
    expect(find.text('Finished'), findsOneWidget);
    expect(find.text('Draft'), findsNothing);
    expect(find.text('Finish'), findsNothing);
    await tester.tap(tile('a'));
    await tester.pump();

    await tester.tap(find.text('Corners'));
    await tester.pump(const Duration(seconds: 1));

    expect(h.calls, isEmpty);
    expect(
      find.text(
        'Corners can no longer be adjusted: the original photo was deleted at Finish.',
      ),
      findsOneWidget,
    );
    await tester.pumpAndSettle(const Duration(seconds: 2));
  });

  testWidgets('reloads when another screen adds a page underneath', (
    tester,
  ) async {
    await h.pump(tester, ['a']);
    await tester.tap(tile('a'));
    await tester.pump();

    await writeBehind(
      h.store,
      h.doc.id,
      (d) => d.insertPageAfter(0, realPage(h.dir, 'cam')),
    );
    await tester.pump();

    expect(tile('cam'), findsOneWidget);
    expect(find.text('2 pages · saved a moment ago'), findsOneWidget);
    expect(find.text('1 selected'), findsOneWidget);

    await tester.tap(find.text('Enhance'));
    await tester.pump();
    expect(await h.storedIds(), ['a', 'cam']);
    expect((await h.stored()).pages[0].filter, ScanFilter.enhance);
  });

  testWidgets('an edit racing another save is re-applied, not lost', (
    tester,
  ) async {
    await h.pump(tester, ['a', 'b']);
    await tester.tap(tile('a'));
    await tester.pump();
    h.store.beforeSave = () => writeBehind(
      h.store,
      h.doc.id,
      (d) => d.insertPageAfter(1, realPage(h.dir, 'cam')),
    );

    await tester.tap(find.text('Gray'));
    await tester.pump();

    expect(h.store.staleSaves, 1);
    expect(await h.storedIds(), ['a', 'b', 'cam']);
    expect((await h.stored()).pages[0].filter, ScanFilter.grayscale);
    expect(tile('cam'), findsOneWidget);
  });

  testWidgets(
    'a document deleted elsewhere leaves through onBack with a message',
    (tester) async {
      await h.pump(tester, ['a']);

      await h.store.delete(h.doc.id);
      await tester.pump();

      expect(h.calls, ['back']);
      expect(find.text(documentGone), findsOneWidget);
      await tester.pumpAndSettle(const Duration(seconds: 5));
    },
  );

  test('savedAgo reads the save time in words', () {
    final now = DateTime(2026, 11, 13, 12);
    String ago(Duration d) => savedAgo(now.subtract(d), now);

    expect(ago(const Duration(seconds: 30)), 'saved a moment ago');
    expect(ago(const Duration(minutes: 5)), 'saved 5 min ago');
    expect(ago(const Duration(hours: 1)), 'saved 1 hour ago');
    expect(ago(const Duration(days: 3)), 'saved 3 days ago');
  });
}
