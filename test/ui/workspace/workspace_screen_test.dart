import 'dart:async';
import 'dart:io';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pagescan/core/model/scan_filter.dart';

import 'package:pagescan/ui/widgets/buttons.dart';
import 'package:pagescan/ui/widgets/paper_thumbnail.dart';
import 'package:pagescan/ui/workspace/page_grid.dart';
import 'package:pagescan/ui/workspace/page_tools.dart';
import 'package:pagescan/ui/workspace/workspace_header.dart';
import 'package:pagescan/ui/workspace/workspace_screen.dart';

import '../app_font.dart';
import 'checking_store.dart';
import 'fakes.dart';
import 'workspace_harness.dart';

/// Whether page [id] shows the selection ring.
bool isSelected(WidgetTester tester, String id) => tester
    .widget<PaperThumbnail>(
      find.descendant(of: tile(id), matching: find.byType(PaperThumbnail)),
    )
    .selected;

void main() {
  late Harness h;

  setUp(() {
    h = Harness(Directory.systemTemp.createTempSync('workspace_test'));
  });

  tearDown(() => h.dir.deleteSync(recursive: true));

  testWidgets('shows the name, page count and pages numbered n of N', (
    tester,
  ) async {
    await h.pump(tester, ['a', 'b', 'c']);

    expect(find.text('Rent contract'), findsOneWidget);
    expect(find.text('3 pages · saved a moment ago'), findsOneWidget);
    expect(find.text('1 / 3'), findsOneWidget);
    expect(addTile, findsOneWidget);
    expect(find.text('Tap a page to edit it.'), findsOneWidget);
    expect(find.text('Reorder'), findsOneWidget);
  });

  testWidgets('one page offers no reorder', (tester) async {
    await h.pump(tester, ['a']);

    expect(find.text('1 / 1'), findsOneWidget);
    expect(find.text('Reorder'), findsNothing);
  });

  testWidgets('tapping a page selects it, tapping again deselects it', (
    tester,
  ) async {
    await h.pump(tester, ['a', 'b']);
    expect(find.text('Turn left'), findsNothing);

    await tapPage(tester, 'b');
    expect(isSelected(tester, 'b'), isTrue);
    expect(isSelected(tester, 'a'), isFalse);
    expect(find.text('Turn left'), findsOneWidget);
    expect(find.text('Reorder'), findsNothing);

    await tapPage(tester, 'b');
    expect(isSelected(tester, 'b'), isFalse);
    expect(find.text('Turn left'), findsNothing);
  });

  testWidgets('a tap beside the pages unselects the page', (tester) async {
    await h.pump(tester, ['a', 'b']);
    await tapPage(tester, 'a');

    await tester.tapAt(tester.getTopLeft(tile('a')) - const Offset(8, -40));
    await tester.pump();

    expect(isSelected(tester, 'a'), isFalse);
    expect(find.text('Turn left'), findsNothing);
  });

  testWidgets('a style picked with no page selected is saved for every page', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    await h.pump(tester, ['a', 'b', 'c']);

    await pickStyle(tester, 'B&W');
    await tester.pump();
    await tester.pump();

    expect(find.text('Style: B&W'), findsOneWidget);
    final stored = await h.stored();
    expect(stored.filter, ScanFilter.blackWhite);
    expect(
      stored.pages.map((p) => p.filter),
      everyElement(ScanFilter.blackWhite),
    );
    final rendered = {
      for (final r in h.flattener.renders)
        if (r.filter == ScanFilter.blackWhite)
          r.flatPath: r.outputPath.replaceFirst('.part.jpg', '.jpg'),
    };
    for (final p in stored.pages) {
      expect(shownPath(tester, p.id), rendered[p.flatPath], reason: p.id);
    }
    await tester.tap(styleButton);
    await tester.pumpAndSettle();
    final options = find.descendant(
      of: find.byType(BottomSheet),
      matching: find.byType(ListTile),
    );
    expect(tester.getSemantics(options.last), isSemantics(isSelected: true));
    semantics.dispose();
  });

  testWidgets('pages show progress while they are drawn with a new style', (
    tester,
  ) async {
    await h.pump(tester, ['a', 'b', 'c']);
    h.flattener.gate = Completer<void>();

    await pickStyle(tester, 'Enhance');
    await tester.pump();
    await tester.pump();

    expect(find.text('Applying Enhance to 3 pages'), findsOneWidget);
    expect(
      tester
          .widget<LinearProgressIndicator>(find.byType(LinearProgressIndicator))
          .value,
      0,
    );
    h.flattener.gate!.complete();
    await tester.pump();
    await tester.pump();
    expect(find.text('Applying Enhance to 3 pages'), findsNothing);
    expect(find.byType(LinearProgressIndicator), findsNothing);
  });

  testWidgets('a style picked while another is drawn ends in the newer one', (
    tester,
  ) async {
    await h.pump(tester, ['a', 'b', 'c']);
    h.flattener.gate = Completer<void>();

    await pickStyle(tester, 'Enhance');
    await tester.pump();
    await tester.pump();
    await pickStyle(tester, 'Gray');
    await tester.pump();
    await tester.pump();
    h.flattener.gate!.complete();
    await tester.pumpAndSettle();

    expect(find.textContaining('Applying'), findsNothing);
    expect(find.byType(LinearProgressIndicator), findsNothing);
    expect(find.text('Style: Gray'), findsOneWidget);
    final stored = await h.stored();
    expect(
      stored.pages.map((p) => p.filter),
      everyElement(ScanFilter.grayscale),
    );
    final gray = {
      for (final r in h.flattener.renders)
        if (r.filter == ScanFilter.grayscale)
          r.flatPath: r.outputPath.replaceFirst('.part.jpg', '.jpg'),
    };
    final shown = [
      for (final p in stored.pages)
        if (tile(p.id).evaluate().isNotEmpty) p,
    ];
    expect(shown, isNotEmpty);
    for (final p in shown) {
      expect(shownPath(tester, p.id), gray[p.flatPath], reason: p.id);
    }
  });

  testWidgets('leaving while a style is drawn throws nothing', (tester) async {
    await h.pump(tester, ['a', 'b', 'c']);
    h.flattener.gate = Completer<void>();

    await pickStyle(tester, 'B&W');
    await tester.pump();
    await tester.pump();
    await tester.pumpWidget(const MaterialApp(home: SizedBox()));
    h.flattener.gate!.complete();
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
  });

  testWidgets('a style that fails to save leaves every page as it was', (
    tester,
  ) async {
    await h.pump(tester, ['a', 'b', 'c']);
    h.store.failNextSave = const FileSystemException('No space left');

    await pickStyle(tester, 'B&W');
    await tester.pump();
    await tester.pump();

    expect(
      find.text('Could not save the change. No space left'),
      findsOneWidget,
    );
    final stored = await h.stored();
    expect(
      stored.pages.map((p) => p.filter),
      everyElement(ScanFilter.original),
    );
    expect(find.text('Style: Original'), findsOneWidget);
    expect(find.textContaining('Applying'), findsNothing);
    await tester.pumpAndSettle(const Duration(seconds: 5));
  });

  testWidgets('a page that cannot be drawn with the style is named', (
    tester,
  ) async {
    await h.pump(tester, ['a', 'b', 'c']);
    File((await h.stored()).pages[1].flatPath).deleteSync();

    await pickStyle(tester, 'Gray');
    await tester.pump();
    await tester.pump();

    expect(tester.takeException(), isA<FileSystemException>());
    expect(find.text('Could not show 1 page with Gray.'), findsOneWidget);
    expect(find.textContaining('Applying'), findsNothing);
    expect(
      (await h.stored()).pages.map((p) => p.filter),
      everyElement(ScanFilter.grayscale),
    );
    await tester.pumpAndSettle(const Duration(seconds: 5));
  });

  testWidgets(
    'the unfiltered flat page shows, turned, until the preview is ready',
    (tester) async {
      await h.pump(tester, ['a']);
      await tapPage(tester, 'a');
      h.flattener.gate = Completer<void>();

      await tester.tap(find.text('Turn right'));
      await tester.pump();

      final rotated = tester.widget<RotatedBox>(
        find.descendant(of: tile('a'), matching: find.byType(RotatedBox)),
      );
      expect(rotated.quarterTurns, 1);
      expect(shownPath(tester, 'a'), (await h.stored()).pages[0].flatPath);

      h.flattener.gate!.complete();
      await tester.pump();
      final settled = tester.widget<RotatedBox>(
        find.descendant(of: tile('a'), matching: find.byType(RotatedBox)),
      );
      expect(settled.quarterTurns, 0);
    },
  );

  testWidgets('turn left and turn right are saved', (tester) async {
    await h.pump(tester, ['a']);
    await tapPage(tester, 'a');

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
    await tapPage(tester, 'b');
    await tester.tap(find.text('Add after'));
    await tester.tap(find.text('Corners'));
    await tester.tap(find.text('Retake'));
    await tester.tap(find.text('Review and export'));

    expect(h.calls, ['add 2', 'add 1', 'corners b', 'retake b', 'export']);
  });

  testWidgets('Review and export carries a forward arrow', (tester) async {
    await h.pump(tester, ['a']);

    expect(
      find.descendant(
        of: find.widgetWithText(PrimaryButton, 'Review and export'),
        matching: find.byIcon(Icons.arrow_forward),
      ),
      findsOneWidget,
    );
  });

  testWidgets(
    'corners are disabled with an explanation on a page without its original',
    (tester) async {
      await h.pump(tester, ['a'], originals: false);
      await tapPage(tester, 'a');

      await tester.tap(find.text('Corners'));
      await tester.pump(const Duration(seconds: 1));

      expect(h.calls, isEmpty);
      expect(
        find.text('Corners can be adjusted until you leave the document.'),
        findsOneWidget,
      );
      await tester.pumpAndSettle(const Duration(seconds: 2));
    },
  );

  testWidgets('reloads when another screen adds a page underneath', (
    tester,
  ) async {
    await h.pump(tester, ['a']);
    await tapPage(tester, 'a');

    await writeBehind(
      h.store,
      h.doc.id,
      (d) => d.insertPageAfter(0, realPage(h.dir, 'cam')),
    );
    await tester.pump();

    expect(tile('cam'), findsOneWidget);
    expect(find.text('2 pages · saved a moment ago'), findsOneWidget);
    expect(isSelected(tester, 'cam'), isTrue);

    await pickStyle(tester, 'Enhance');
    await tester.pump();
    expect(await h.storedIds(), ['a', 'cam']);
    expect((await h.stored()).pages[1].filter, ScanFilter.enhance);
  });

  testWidgets('deleting the selected page hides its tools', (tester) async {
    await h.pump(tester, ['a', 'b']);
    await tapPage(tester, 'b');

    await tester.tap(find.text('Delete'));
    await tester.pump();

    expect(find.byType(PageTools), findsNothing);
    expect(find.text('Tap a page to edit it.'), findsOneWidget);
    await outlastUndo(tester);
  });

  testWidgets('after Add after, the tools turn the new page, not the old one', (
    tester,
  ) async {
    await h.pump(tester, ['a', 'b', 'c']);
    await tapPage(tester, 'b');
    await tester.tap(find.text('Add after'));
    await writeBehind(
      h.store,
      h.doc.id,
      (d) => d.insertPageAfter(1, realPage(h.dir, 'cam')),
    );
    await tester.pump();

    await tester.tap(find.text('Turn left'));
    await tester.pump();

    final turns = [for (final p in (await h.stored()).pages) p.quarterTurns];
    expect(await h.storedIds(), ['a', 'b', 'cam', 'c']);
    expect(turns, [0, 0, 3, 0]);
  });

  testWidgets('a newer style pick stops the drawing of the older one', (
    tester,
  ) async {
    await h.pump(tester, [for (var i = 0; i < 8; i++) 'p$i']);
    tester.view.physicalSize = const Size(412, 915);
    await tester.pumpAndSettle();
    h.flattener.gate = Completer<void>();

    await pickStyle(tester, 'Enhance');
    await pickStyle(tester, 'Gray');
    h.flattener.gate!.complete();
    await tester.pumpAndSettle();

    final enhanced = h.flattener.renders.where(
      (r) => r.filter == ScanFilter.enhance,
    );
    expect(enhanced.length, lessThan(8));
    await outlastUndo(tester);
  });

  testWidgets('an edit racing another save is re-applied, not lost', (
    tester,
  ) async {
    await h.pump(tester, ['a', 'b']);
    await tapPage(tester, 'a');
    h.store.beforeSave = () => writeBehind(
      h.store,
      h.doc.id,
      (d) => d.insertPageAfter(1, realPage(h.dir, 'cam')),
    );

    await pickStyle(tester, 'Gray');
    await tester.pump();

    expect(h.store.staleSaves, 1);
    expect(await h.storedIds(), ['a', 'b', 'cam']);
    expect((await h.stored()).pages[0].filter, ScanFilter.grayscale);
    expect(tile('cam'), findsOneWidget);
  });

  testWidgets('rename saves the trimmed name and refuses an empty one', (
    tester,
  ) async {
    await h.pump(tester, ['a']);

    await tester.tap(find.text('Rent contract'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '   ');
    await tester.pump();
    final rename = find.widgetWithText(TextButton, 'Rename');
    expect(tester.widget<TextButton>(rename).onPressed, isNull);

    await tester.enterText(find.byType(TextField), '  Lease 2026 ');
    await tester.pump();
    await tester.tap(rename);
    await tester.pumpAndSettle();

    expect((await h.stored()).name, 'Lease 2026');
    expect(find.text('Lease 2026'), findsOneWidget);
  });

  testWidgets('cancelling rename keeps the name', (tester) async {
    await h.pump(tester, ['a']);
    await tester.tap(find.text('Rent contract'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Other');

    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();

    expect((await h.stored()).name, 'Rent contract');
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

  testWidgets(
    'delete hides the page and keeps its files until undo time is up',
    (tester) async {
      await h.pump(tester, ['a', 'b', 'c']);
      await tapPage(tester, 'b');

      await tester.tap(find.text('Delete'));
      await tester.pump();

      expect(tile('b'), findsNothing);
      expect(find.text('2 pages · saved a moment ago'), findsOneWidget);
      expect(find.text('Page 2 deleted'), findsOneWidget);
      expect(await h.storedIds(), ['a', 'b', 'c']);
      expect(h.store.deletedPaths, isEmpty);

      await outlastUndo(tester);

      expect(await h.storedIds(), ['a', 'c']);
      expect(h.store.deletedPaths, [
        h.doc.pages[1].originalPath,
        h.doc.pages[1].flatPath,
      ]);
    },
  );

  testWidgets('undo brings the deleted page back and deletes nothing', (
    tester,
  ) async {
    await h.pump(tester, ['a', 'b']);
    await tapPage(tester, 'a');
    await tester.tap(find.text('Delete'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Undo'));
    await outlastUndo(tester);

    expect(tile('a'), findsOneWidget);
    expect(await h.storedIds(), ['a', 'b']);
    expect(h.store.deletedPaths, isEmpty);
  });

  testWidgets('edits during the undo window keep the deleted page stored', (
    tester,
  ) async {
    await h.pump(tester, ['a', 'b']);
    await tapPage(tester, 'a');
    await tester.tap(find.text('Delete'));
    await tester.pump();

    await tapPage(tester, 'b');
    await pickStyle(tester, 'Enhance');
    await tester.pump();

    expect(await h.storedIds(), ['a', 'b']);
    expect(h.store.deletedPaths, isEmpty);
    expect(isSelected(tester, 'b'), isTrue);
    expect(find.text('1 / 1'), findsOneWidget);
    await outlastUndo(tester);
    expect(await h.storedIds(), ['b']);
    expect((await h.stored()).pages.single.filter, ScanFilter.enhance);
  });

  for (final route in ['export', 'add 1', 'back']) {
    testWidgets('a double tap on $route while a removal saves leaves once', (
      tester,
    ) async {
      await h.pump(tester, ['a', 'b', 'c']);
      await tapPage(tester, 'b');
      await tester.tap(find.text('Delete'));
      await tester.pump();
      final hold = Completer<void>();
      h.store.beforeSave = () => hold.future;
      final target = switch (route) {
        'export' => find.text('Review and export'),
        'add 1' => addTile,
        _ => find.bySemanticsLabel('Back to library'),
      };

      await tester.tap(target);
      await tester.pump();
      await tester.tap(target, warnIfMissed: false);
      await tester.pump();
      hold.complete();
      await tester.pumpAndSettle();

      expect(h.calls, [route]);
    });
  }

  for (final (held, backs) in [
    ('removal', ['system', 'system']),
    ('removal', ['button', 'system']),
    ('removal', ['system', 'button']),
    ('filter', ['button', 'system']),
  ]) {
    testWidgets(
      'two backs (${backs.join(', ')}) while a $held saves pop once',
      (tester) async {
        await h.pump(tester, ['a', 'b', 'c']);
        final pops = _PopLog();
        final navigator = GlobalKey<NavigatorState>();
        await tester.pumpWidget(
          MaterialApp(
            navigatorKey: navigator,
            navigatorObservers: [pops],
            home: const Scaffold(body: Text('library')),
          ),
        );
        navigator.currentState!.push(
          MaterialPageRoute<void>(
            builder: (context) =>
                h.screen(onBack: () => Navigator.pop(context)),
          ),
        );
        await tester.pumpAndSettle();
        await tapPage(tester, 'b');
        final hold = Completer<void>();
        if (held == 'removal') {
          await tester.tap(find.text('Delete'));
          await tester.pump();
          h.store.beforeSave = () => hold.future;
        } else {
          h.store.beforeSave = () => hold.future;
          await pickStyle(tester, 'Enhance');
          await tester.pump();
        }
        final popsBefore = pops.count;

        for (final back in backs) {
          if (back == 'system') {
            await tester.binding.handlePopRoute();
          } else {
            await tester.tap(
              find.bySemanticsLabel('Back to library'),
              warnIfMissed: false,
            );
          }
          await tester.pump();
        }
        hold.complete();
        await tester.pumpAndSettle();

        expect(pops.count - popsBefore, 1);
        expect(find.text('library'), findsOneWidget);
        expect(
          await h.storedIds(),
          held == 'removal' ? ['a', 'c'] : ['a', 'b', 'c'],
        );
      },
    );
  }

  testWidgets('a message that timed out is not shown again on leaving', (
    tester,
  ) async {
    await h.pump(tester, ['a', 'b']);
    await tapPage(tester, 'a');
    h.store.failNextSave = const FileSystemException('disk full');
    await pickStyle(tester, 'Enhance');
    await outlastUndo(tester);
    expect(find.text('Could not save the change. disk full'), findsNothing);

    await tester.tap(find.text('Review and export'));
    await tester.pumpAndSettle();

    expect(h.calls, ['export']);
    expect(find.text('Could not save the change. disk full'), findsNothing);
  });

  testWidgets('page tools are ignored while leaving', (tester) async {
    await h.pump(tester, ['a', 'b', 'c']);
    await tapPage(tester, 'b');
    final hold = Completer<void>();
    h.store.beforeSave = () => hold.future;
    await pickStyle(tester, 'Enhance');
    await tester.pump();

    await tester.tap(find.text('Review and export'));
    await tester.pump();
    await tester.tap(find.text('Delete'), warnIfMissed: false);
    await tester.pump();
    hold.complete();
    await tester.pumpAndSettle();

    expect(h.idsAtCall, [
      ['a', 'b', 'c'],
    ]);
    expect(find.text('Page 2 deleted'), findsNothing);
  });

  testWidgets(
    'an error queued behind a delete message still shows after leaving',
    (tester) async {
      await h.pump(tester, ['a', 'b', 'c']);
      await tapPage(tester, 'a');
      await tester.tap(find.text('Delete'));
      await tester.pump();
      await tapPage(tester, 'b');
      h.store.failNextSave = const FileSystemException('disk full');
      await pickStyle(tester, 'Enhance');
      await tester.pump();

      tester.widget<PrimaryButton>(find.byType(PrimaryButton)).onPressed!();
      await tester.pumpAndSettle();

      expect(h.calls, ['export']);
      expect(find.text('Could not save the change. disk full'), findsOneWidget);
      await outlastUndo(tester);
    },
  );

  testWidgets('leaving clears a delete message queued behind another', (
    tester,
  ) async {
    await h.pump(tester, ['a', 'b', 'c']);
    await tapPage(tester, 'a');
    h.store.failNextSave = const FileSystemException('disk full');
    await pickStyle(tester, 'Enhance');
    await tester.pumpAndSettle();
    await tapPage(tester, 'b');

    await tester.tap(find.text('Delete'));
    await tester.pump();
    tester.widget<PrimaryButton>(find.byType(PrimaryButton)).onPressed!();
    await tester.pumpAndSettle();

    expect(h.calls, ['export']);
    expect(find.text('Page 2 deleted'), findsNothing);
    await outlastUndo(tester);
  });

  for (final route in ['export', 'add 1', 'corners c', 'retake c', 'back']) {
    testWidgets('$route during the undo window first saves the removal', (
      tester,
    ) async {
      await h.pump(tester, ['a', 'b', 'c']);
      await tapPage(tester, 'b');
      await tester.tap(find.text('Delete'));
      await tester.pump();
      if (route.endsWith(' c')) {
        await tapPage(tester, 'c');
        final tool = route == 'corners c' ? 'Corners' : 'Retake';
        await tester.tap(find.text(tool));
      } else {
        await tester.tap(switch (route) {
          'export' => find.text('Review and export'),
          'add 1' => addTile,
          _ => find.bySemanticsLabel('Back to library'),
        });
      }
      await tester.pumpAndSettle();

      expect(h.calls, [route]);
      expect(h.idsAtCall, [
        ['a', 'c'],
      ]);
      expect(find.text('Page 2 deleted'), findsNothing);
    });
  }

  testWidgets(
    'system back during the undo window saves the removal, then leaves',
    (tester) async {
      await h.pump(tester, ['a', 'b']);
      await tapPage(tester, 'b');
      await tester.tap(find.text('Delete'));
      await tester.pump();

      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();

      expect(h.calls, ['back']);
      expect(h.idsAtCall, [
        ['a'],
      ]);
    },
  );

  testWidgets('a removal that cannot be saved shows the page again', (
    tester,
  ) async {
    await h.pump(tester, ['a', 'b']);
    await tapPage(tester, 'b');
    await tester.tap(find.text('Delete'));
    await tester.pump();

    h.store.failNextSave = const FileSystemException('disk full');
    await outlastUndo(tester);

    expect(tile('b'), findsOneWidget);
    expect(await h.storedIds(), ['a', 'b']);
    expect(find.text('Could not save the change. disk full'), findsOneWidget);
  });

  testWidgets('deleting the last page shows the empty state', (tester) async {
    await h.pump(tester, ['a']);
    await tapPage(tester, 'a');
    await tester.tap(find.text('Delete'));
    await outlastUndo(tester);

    expect(find.text('No pages yet'), findsOneWidget);
    expect(find.text('0 pages · saved a moment ago'), findsOneWidget);
    await tester.tap(find.text('Scan a page'));
    expect(h.calls, ['add -1']);
    await tester.tap(find.text('Review and export'));
    expect(h.calls, ['add -1']);
  });

  testWidgets('in Reorder a long-press drag moves pages; Done shows the list', (
    tester,
  ) async {
    await h.pump(tester, ['a', 'b', 'c']);
    await tester.tap(find.text('Reorder'));
    await tester.pump();

    final drag = await tester.startGesture(tester.getCenter(tile('a')));
    await tester.pump(kLongPressTimeout + const Duration(milliseconds: 100));
    await drag.moveTo(tester.getCenter(tile('c')));
    await tester.pump();
    await drag.up();
    await tester.pumpAndSettle();

    expect(await h.storedIds(), ['b', 'c', 'a']);

    await tester.tap(find.text('Done'));
    await tester.pump();
    expect(find.byType(PageGrid), findsNothing);
    expect(
      find.descendant(of: tile('b'), matching: find.byType(PagePreview)),
      findsOneWidget,
    );
    expect(find.text('1 / 3'), findsOneWidget);
    expect(
      tester.getTopLeft(tile('b')).dy,
      lessThan(tester.getTopLeft(tile('c')).dy),
    );
  });

  testWidgets('system back in Reorder returns to the list, not the library', (
    tester,
  ) async {
    await h.pump(tester, ['a', 'b']);
    await tester.tap(find.text('Reorder'));
    await tester.pump();

    await tester.binding.handlePopRoute();
    await tester.pump();

    expect(find.byType(PageGrid), findsNothing);
    expect(find.text('Reorder'), findsOneWidget);
    expect(h.calls, isEmpty);
  });

  testWidgets('screen readers move a page with its custom actions', (
    tester,
  ) async {
    await h.pump(tester, ['a', 'b', 'c']);
    await tester.tap(find.text('Reorder'));
    await tester.pump();
    Map<CustomSemanticsAction, VoidCallback> actions(String id) => tester
        .widget<Semantics>(
          find.descendant(
            of: tile(id),
            matchRoot: true,
            matching: find.byWidgetPredicate(
              (w) =>
                  w is Semantics && w.properties.customSemanticsActions != null,
            ),
          ),
        )
        .properties
        .customSemanticsActions!;

    expect(actions('a').keys.map((a) => a.label), ['Move later']);
    actions('a').values.single();
    await tester.pump();
    expect(await h.storedIds(), ['b', 'a', 'c']);

    actions('c').entries.single.value();
    await tester.pump();
    expect(await h.storedIds(), ['b', 'c', 'a']);
  });

  testWidgets('a failed save says so and shows what the store still holds', (
    tester,
  ) async {
    await h.pump(tester, ['a']);
    await tapPage(tester, 'a');
    h.store.failNextSave = const FileSystemException('No space left');

    await tester.tap(find.text('Turn right'));
    await tester.pump();

    expect(
      find.text('Could not save the change. No space left'),
      findsOneWidget,
    );
    expect((await h.stored()).pages.single.quarterTurns, 0);
    await tester.tap(find.text('Turn right'));
    await tester.pump();
    expect((await h.stored()).pages.single.quarterTurns, 1);
    await tester.pumpAndSettle(const Duration(seconds: 5));
  });

  testWidgets('renaming with the keyboard up fits 320 wide at text scale 2', (
    tester,
  ) async {
    await h.pump(tester, ['a', 'b', 'c']);
    phone(tester, width: 320, textScale: 2);
    tester.view.viewInsets = const FakeViewPadding(bottom: 300);
    addTearDown(tester.view.resetViewInsets);
    await tester.pumpAndSettle();

    await tester.tap(find.text('Rent contract'));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.text('Rename document'), findsOneWidget);
  });

  testWidgets('the keyboard over a selected page at text scale 1.5 fits', (
    tester,
  ) async {
    await loadAppFont();
    await h.pump(tester, ['a', 'b', 'c']);
    phone(tester, width: 320, textScale: 1.5);
    await tapPage(tester, 'a');
    await tester.pumpAndSettle();
    tester.view.viewInsets = const FakeViewPadding(bottom: 300);
    addTearDown(tester.view.resetViewInsets);
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    await tester.ensureVisible(find.text('Rent contract'));
    await tester.tap(find.text('Rent contract'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.text('Rename document'), findsOneWidget);
  });

  for (final width in [320.0, 360.0, 393.0, 412.0]) {
    for (final scale in [1.0, 1.15, 1.3, 1.5, 2.0]) {
      testWidgets('header and bottom bar show in full at $width px, '
          'scale $scale', (tester) async {
        await loadAppFont();
        await h.pump(tester, ['a', 'b']);
        phone(tester, width: width, textScale: scale);
        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull);
        expectWhole(tester, [
          'Rent contract',
          '2 pages · saved a moment ago',
          'Review and export',
        ]);
      });
    }
  }

  testWidgets('fits 320 wide at text scale 2 with labelled 48 tap targets', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    await loadAppFont();
    await h.pump(tester, ['a', 'b', 'c', 'd']);
    phone(tester, width: 320, textScale: 2);
    await tapPage(tester, 'a');
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expectWhole(tester, [
      'Rent contract',
      '4 pages · saved a moment ago',
      'Style: Original',
      'Review and export',
    ]);
    await tester.scrollUntilVisible(
      find.text('Turn right'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    expectWhole(tester, ['Corners', 'Turn right']);
    await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
    await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
    semantics.dispose();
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
    await tapPage(tester, 'a');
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
    await tapPage(tester, 'a');
    final hold = Completer<void>();
    h.store.beforeSave = () => hold.future;

    await pickStyle(tester, 'Gray');
    await tester.tap(find.text('Turn right'));
    await tester.pump();
    h.store.failNextSave = const FileSystemException('No space left');
    hold.complete();
    await tester.pump();

    expect(find.textContaining('No space left'), findsOneWidget);
    expect((await h.stored()).pages.single.quarterTurns, 1);
    expect(shownTurns(tester, 'a'), 1);
    expect(isSelected(tester, 'a'), isTrue);
    await tester.pumpAndSettle(const Duration(seconds: 5));
  });

  testWidgets('an outside change landing just after this save is shown', (
    tester,
  ) async {
    await h.pump(tester, ['a']);
    await tapPage(tester, 'a');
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

    await pickStyle(tester, 'Gray');
    await tester.pump();
    await tester.pump();

    expect(tile('cam'), findsOneWidget);
  });

  testWidgets('a slow reload from before a save never shows its old copy', (
    tester,
  ) async {
    await h.pump(tester, ['a']);
    await tapPage(tester, 'a');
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
    await tapPage(tester, 'a');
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
    await tapPage(tester, 'a');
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
    await tapPage(tester, 'a');
    final hold = Completer<void>();
    h.store.beforeSave = () => hold.future;

    await pickStyle(tester, 'Enhance');
    await pickStyle(tester, 'Gray');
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

/// Counts the routes popped.
class _PopLog extends NavigatorObserver {
  var count = 0;

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) => count++;
}
