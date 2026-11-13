import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:pagescan/core/model/scan_document.dart';
import 'package:pagescan/core/model/scan_filter.dart';

import 'package:pagescan/ui/workspace/page_grid.dart';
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

  testWidgets('another change before the screen is gone leaves only once', (
    tester,
  ) async {
    await h.pump(tester, ['a']);

    await h.store.delete(h.doc.id);
    await tester.pump();
    await h.store.create(name: 'Other');
    await tester.pump();

    expect(h.calls, ['back']);
    await tester.pumpAndSettle(const Duration(seconds: 5));
  });

  test('savedAgo reads the save time in words', () {
    final now = DateTime(2026, 11, 13, 12);
    String ago(Duration d) => savedAgo(now.subtract(d), now);

    expect(ago(const Duration(seconds: 30)), 'saved a moment ago');
    expect(ago(const Duration(minutes: 5)), 'saved 5 min ago');
    expect(ago(const Duration(hours: 1)), 'saved 1 hour ago');
    expect(ago(const Duration(days: 3)), 'saved 3 days ago');
  });

  int shownTurns(WidgetTester tester, String id) => tester
      .widget<PagePreview>(
        find.descendant(of: tile(id), matching: find.byType(PagePreview)),
      )
      .page
      .quarterTurns;

  testWidgets('a save that stays stale says so and shows what is stored', (
    tester,
  ) async {
    await h.pump(tester, ['a']);
    await tester.tap(tile('a'));
    await tester.pump();
    h.store.staleEveryTime = true;

    await tester.tap(find.text('Turn right'));
    await tester.pump();

    expect(tester.takeException(), isNull);
    expect(find.text(saveFailed), findsOneWidget);
    expect(shownTurns(tester, 'a'), 0);
    await tester.pumpAndSettle(const Duration(seconds: 5));
  });

  testWidgets('a full disk mid-queue says so and shows what is stored', (
    tester,
  ) async {
    await h.pump(tester, ['a']);
    await tester.tap(tile('a'));
    await tester.pump();
    final hold = Completer<void>();
    h.store.beforeSave = () => hold.future;

    await tester.tap(find.text('Gray'));
    await tester.tap(find.text('Turn right'));
    await tester.pump();
    h.store.failNextSave = const FileSystemException('No space left');
    hold.complete();
    await tester.pump();

    expect(find.textContaining('No space left'), findsOneWidget);
    expect((await h.stored()).pages.single.quarterTurns, 1);
    expect(shownTurns(tester, 'a'), 1);
    expect(find.text('1 selected'), findsOneWidget);
    await tester.pumpAndSettle(const Duration(seconds: 5));
  });

  testWidgets('an outside change landing just after this save is shown', (
    tester,
  ) async {
    await h.pump(tester, ['a']);
    await tester.tap(tile('a'));
    await tester.pump();
    h.store.afterSave = () async {
      await writeBehind(
        h.store,
        h.doc.id,
        (d) => d.insertPageAfter(0, realPage(h.dir, 'cam')),
      );
      for (var i = 0; i < 20; i++) {
        await Future<void>.value();
      }
    };

    await tester.tap(find.text('Gray'));
    await tester.pump();
    await tester.pump();

    expect(tile('cam'), findsOneWidget);
  });

  testWidgets('a slow reload from before a save never shows its old copy', (
    tester,
  ) async {
    await h.pump(tester, ['a']);
    await tester.tap(tile('a'));
    await tester.pump();
    final stored = await h.stored();
    final hold = Completer<void>();
    h.store.holdNextGet = hold;
    await h.store.save(stored.rename('Lease'));
    await tester.pump();

    await tester.tap(find.text('Turn left'));
    await tester.pump();
    hold.complete();
    await tester.pump();

    expect(shownTurns(tester, 'a'), 3);
    expect(find.text('Lease'), findsOneWidget);
  });

  testWidgets('an outside change during a held save keeps the unsaved edit', (
    tester,
  ) async {
    await h.pump(tester, ['a']);
    await tester.tap(tile('a'));
    await tester.pump();
    final hold = Completer<void>();
    h.store.beforeSave = () async {
      await writeBehind(h.store, h.doc.id, (d) => d.rename('Lease'));
      await hold.future;
    };

    await tester.tap(find.text('Turn right'));
    await tester.pump();
    await tester.pump();
    expect(shownTurns(tester, 'a'), 1);

    hold.complete();
    await tester.pump();
    await tester.pump();
    expect(shownTurns(tester, 'a'), 1);
    expect(find.text('Lease'), findsOneWidget);
  });

  testWidgets('a finished save never hides edits still queued behind it', (
    tester,
  ) async {
    await h.pump(tester, ['a']);
    await tester.tap(tile('a'));
    await tester.pump();
    final first = Completer<void>();
    final second = Completer<void>();
    h.store.beforeSave = () => first.future;

    await tester.tap(find.text('Turn right'));
    await tester.tap(find.text('Turn right'));
    await tester.pump();
    h.store.beforeSave = () => second.future;
    first.complete();
    await tester.pump();

    expect(shownTurns(tester, 'a'), 2);
    second.complete();
    await tester.pump();
    expect(shownTurns(tester, 'a'), 2);
  });

  testWidgets('edits are saved in the order they were made', (tester) async {
    await h.pump(tester, ['a']);
    await tester.tap(tile('a'));
    await tester.pump();
    final hold = Completer<void>();
    h.store.beforeSave = () => hold.future;

    await tester.tap(find.text('Enhance'));
    await tester.tap(find.text('Gray'));
    await tester.pump();
    hold.complete();
    await tester.pump();

    expect((await h.stored()).pages.single.filter, ScanFilter.grayscale);
  });

  testWidgets('a document that cannot be read leaves with the reason', (
    tester,
  ) async {
    h.store.failNextGet = const FileSystemException('Permission denied');
    await h.pump(tester, ['a']);

    expect(h.calls, ['back']);
    expect(find.textContaining('Permission denied'), findsOneWidget);
    for (final seconds in [1, 5, 1]) {
      await tester.pump(Duration(seconds: seconds));
    }
  });

  testWidgets('a failed reload keeps the document on screen', (tester) async {
    await h.pump(tester, ['a']);

    await writeBehind(h.store, h.doc.id, (d) => d.rename('Lease'));
    h.store.failNextGet = const FileSystemException('Permission denied');
    await tester.pump();

    expect(tester.takeException(), isNull);
    expect(h.calls, isEmpty);
    expect(tile('a'), findsOneWidget);
  });

  testWidgets('a reload overtaken by a newer one fails quietly', (
    tester,
  ) async {
    await h.pump(tester, ['a']);
    final hold = Completer<void>();
    final current = await h.stored();
    h.store
      ..holdNextGet = hold
      ..failNextGet = const FileSystemException('Permission denied');
    await h.store.save(current.rename('Lease'));
    await tester.pump();
    expect(h.store.holdNextGet, isNull);
    await writeBehind(h.store, h.doc.id, (d) => d.rename('Lease 2'));
    await tester.pump();

    hold.complete();
    await tester.pump();

    expect(find.text('Lease 2'), findsOneWidget);
    expect(find.textContaining('Could not'), findsNothing);
    expect(h.calls, isEmpty);
  });
}
