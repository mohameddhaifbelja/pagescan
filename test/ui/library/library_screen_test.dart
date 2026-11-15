import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pagescan/core/model/scan_document.dart';
import 'package:pagescan/core/model/scan_filter.dart';
import 'package:pagescan/ui/workspace/preview_cache.dart';
import 'package:pagescan/testing/fakes.dart';

import '../workspace/fakes.dart' show WritingFlattener, writePng;
import 'captured_log.dart';
import 'library_host.dart';

class FailingStore extends InMemoryDocumentStore {
  var failing = true;

  @override
  Future<List<ScanDocument>> list() async {
    if (failing) {
      throw const FileSystemException('unreadable', '/secret_zz/docs');
    }
    return super.list();
  }
}

/// Holds each `list()` result until its gate opens, so loads can finish out of order.
class GatedStore extends InMemoryDocumentStore {
  final gates = <Completer<void>>[];

  @override
  Future<List<ScanDocument>> list() async {
    final documents = await super.list();
    final gate = Completer<void>();
    gates.add(gate);
    await gate.future;
    return documents;
  }
}

/// Records the platform calls the app makes, such as `SystemNavigator.pop`.
List<String> recordPlatform(WidgetTester tester) {
  final calls = <String>[];
  final messenger = tester.binding.defaultBinaryMessenger;
  messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
    calls.add(call.method);
    return null;
  });
  addTearDown(
    () => messenger.setMockMethodCallHandler(SystemChannels.platform, null),
  );
  return calls;
}

Finder card() => find.text('Continue your draft');

void main() {
  testWidgets('shows a loading state until the documents arrive', (
    tester,
  ) async {
    final shelf = Shelf();
    await shelf.seed('Taxes');
    await pumpLibrary(tester, shelf.store, settle: false);
    expect(find.bySemanticsLabel('Loading your scans'), findsOneWidget);
    await tester.pump();
    expect(find.bySemanticsLabel('Loading your scans'), findsNothing);
    expect(find.text('Taxes'), findsOneWidget);
  });

  testWidgets('an empty store shows the first-launch screen', (tester) async {
    final calls = await pumpLibrary(tester, Shelf().store);
    expect(find.text('Your scans'), findsOneWidget);
    expect(find.text('Scan your first page'), findsOneWidget);
    expect(find.byType(TextField), findsNothing);
    expect(find.bySemanticsLabel('Settings'), findsNothing);
    await tester.tap(find.text('Scan a page'));
    await tester.tap(find.text('Or import a photo from your gallery'));
    expect(calls.log, ['scan', 'import']);
  });

  testWidgets('says how many scans could not be read, beside the documents', (
    tester,
  ) async {
    final shelf = Shelf();
    await shelf.seed('Receipts');
    shelf.store.unreadable = 2;
    await pumpLibrary(tester, shelf.store);
    expect(find.text("2 scans couldn't be read"), findsOneWidget);
    expect(find.text('Receipts'), findsWidgets);
  });

  testWidgets(
    'one unreadable scan is named in the singular on the empty screen',
    (tester) async {
      final store = Shelf().store..unreadable = 1;
      await pumpLibrary(tester, store, width: 320, textScale: 2);
      expect(find.text("1 scan couldn't be read"), findsOneWidget);
      expect(find.text('Scan your first page'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('no note when every scan was read', (tester) async {
    await pumpLibrary(tester, Shelf().store);
    expect(find.textContaining("couldn't be read"), findsNothing);
  });

  testWidgets('tiles render each first page with its filter', (tester) async {
    final dir = Directory.systemTemp.createTempSync('library_previews');
    addTearDown(() => dir.deleteSync(recursive: true));
    final flat = '${dir.path}/flat.png';
    writePng(flat);
    final shelf = Shelf();
    final doc = await shelf.seed('Receipts', flatPath: flat);
    await shelf.store.save(
      doc.setFilter(doc.pages.first.id, ScanFilter.grayscale),
    );
    final flattener = WritingFlattener();
    await pumpLibrary(
      tester,
      shelf.store,
      previews: PreviewCache(
        flattener: flattener,
        directory: Directory('${dir.path}/previews'),
      ),
    );
    await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    expect(flattener.renders.single.flatPath, flat);
    expect(flattener.renders.single.filter, ScanFilter.grayscale);
  });

  testWidgets('a failed listing logs its error type, never its path', (
    tester,
  ) async {
    final logged = await capturedLog(() => pumpLibrary(tester, FailingStore()));
    expect(logged, hasLength(1));
    expect(logged.single, contains('FileSystemException'));
    expect(logged.single, isNot(contains('secret_zz')));
  });

  testWidgets('a store that throws shows an error and retries', (tester) async {
    final store = FailingStore();
    await store.create(name: 'Lease');
    await pumpLibrary(tester, store);
    expect(find.text("Couldn't load your scans"), findsOneWidget);
    store.failing = false;
    await tester.tap(find.text('Try again'));
    await tester.pump();
    expect(find.text("Couldn't load your scans"), findsNothing);
    expect(find.text('Lease'), findsWidgets);
  });

  testWidgets('the latest draft is offered to continue, the rest in Recent', (
    tester,
  ) async {
    final shelf = Shelf();
    await shelf.seed('Lecture notes', pages: 12, daysAgo: 11);
    await shelf.seed('Car insurance', pages: 3, daysAgo: 4);
    await shelf.seed('Old draft', finished: false, daysAgo: 6);
    await shelf.seed('Pharmacy receipt', daysAgo: 1);
    final rent = await shelf.seed('Rent contract', pages: 5, finished: false);
    final calls = await pumpLibrary(tester, shelf.store);

    expect(card(), findsOneWidget);
    expect(find.text('Rent contract'), findsOneWidget);
    expect(find.text('Recent'), findsOneWidget);
    expect(find.text('4 documents'), findsOneWidget);
    expect(find.text('9 Nov · 3 pages'), findsOneWidget);
    expect(find.text('2 Nov · 12 pages'), findsOneWidget);

    await tester.tap(card());
    await tester.tap(find.text('Car insurance'));
    await tester.tap(find.bySemanticsLabel('Settings'));
    await tester.tap(find.text('Import'));
    await tester.tap(find.text('Scan a page'));
    expect(calls.log, [
      'open ${rent.id}',
      'open doc-1',
      'settings',
      'import',
      'scan',
    ]);
  });

  testWidgets('without a draft there is no card and every document is listed', (
    tester,
  ) async {
    final shelf = Shelf();
    await shelf.seed('Car insurance', pages: 3, daysAgo: 4);
    await shelf.seed('Pharmacy receipt', daysAgo: 1);
    await pumpLibrary(tester, shelf.store, settings: false);
    expect(card(), findsNothing);
    expect(find.text('2 documents'), findsOneWidget);
    expect(find.bySemanticsLabel('Settings'), findsNothing);
  });

  testWidgets('the library follows store changes', (tester) async {
    final shelf = Shelf();
    await pumpLibrary(tester, shelf.store);
    expect(find.text('Scan your first page'), findsOneWidget);

    final doc = await shelf.seed('Payslip');
    await tester.pump();
    expect(find.text('Payslip'), findsOneWidget);
    expect(find.text('1 document'), findsOneWidget);

    await shelf.store.delete(doc.id);
    await tester.pump();
    expect(find.text('Scan your first page'), findsOneWidget);
  });

  testWidgets('the grid scrolls under a fixed bottom bar', (tester) async {
    final shelf = Shelf();
    for (var i = 0; i < 24; i++) {
      await shelf.seed('Doc $i', daysAgo: i);
    }
    await pumpLibrary(tester, shelf.store);
    final barTop = tester.getTopLeft(find.text('Scan a page')).dy;
    await tester.drag(find.text('Doc 0'), const Offset(0, -2000));
    await tester.pump();
    expect(find.text('Doc 23'), findsOneWidget);
    expect(tester.getTopLeft(find.text('Scan a page')).dy, barTop);
  });

  for (final (width, scale) in [(320.0, 1.0), (320.0, 2.0), (390.0, 2.0)]) {
    testWidgets('long names ellipsize without overflow at $width px, '
        'text scale $scale', (tester) async {
      final shelf = Shelf();
      final long = 'Quarterly statement ' * 6;
      await shelf.seed(long, pages: 3, daysAgo: 2);
      await shelf.seed('$long draft', finished: false);
      await pumpLibrary(tester, shelf.store, width: width, textScale: scale);
      expect(tester.takeException(), isNull);
      Text name(String text) => tester.widget<Text>(find.text(text));
      expect(name('$long draft').maxLines, 1);
      expect(name('$long draft').overflow, TextOverflow.ellipsis);
      await tester.scrollUntilVisible(
        find.text(long),
        200,
        scrollable: find
            .descendant(
              of: find.byType(CustomScrollView),
              matching: find.byType(Scrollable),
            )
            .first,
      );
      expect(tester.takeException(), isNull);
      expect(name(long).maxLines, 2);
      expect(name(long).overflow, TextOverflow.ellipsis);
    });
  }

  testWidgets('a slow older load never replaces a newer one', (tester) async {
    final store = GatedStore();
    await store.create(name: 'Old');
    await pumpLibrary(tester, store);
    await store.create(name: 'New');
    await tester.pump();
    expect(store.gates, hasLength(2));
    store.gates[1].complete();
    await tester.pump();
    expect(find.text('New'), findsOneWidget);
    store.gates[0].complete();
    await tester.pump();
    expect(find.text('New'), findsOneWidget);
  });

  testWidgets('a failed load recovers on the next store change', (
    tester,
  ) async {
    final store = FailingStore();
    await pumpLibrary(tester, store);
    expect(find.text("Couldn't load your scans"), findsOneWidget);
    store.failing = false;
    await store.create(name: 'Fresh');
    await tester.pump();
    expect(find.text("Couldn't load your scans"), findsNothing);
    expect(find.text('Fresh'), findsWidgets);
  });

  testWidgets('the open keyboard hides the bottom bar', (tester) async {
    final shelf = Shelf();
    for (var i = 0; i < 6; i++) {
      await shelf.seed('Doc $i', daysAgo: i);
    }
    await pumpLibrary(
      tester,
      shelf.store,
      width: 360,
      height: 640,
      textScale: 2,
    );
    await tester.tap(find.byType(TextField));
    await tester.pump();
    tester.view.viewInsets = FakeViewPadding(
      bottom: 260 * tester.view.devicePixelRatio,
    );
    await tester.pump();
    expect(tester.takeException(), isNull);
    expect(find.text('Scan a page'), findsNothing);
  });

  testWidgets('back clears a typed search instead of leaving', (tester) async {
    final shelf = Shelf();
    await shelf.seed('Taxes', daysAgo: 1);
    await shelf.seed('Lease', daysAgo: 2);
    await pumpLibrary(tester, shelf.store);
    await tester.enterText(find.byType(TextField), 'tax');
    await tester.pump();
    expect(find.text('Lease'), findsNothing);
    await tester.binding.handlePopRoute();
    await tester.pump();
    expect(find.text('tax'), findsNothing);
    expect(find.text('Lease'), findsOneWidget);
  });

  testWidgets('dragging the list closes the keyboard', (tester) async {
    final shelf = Shelf();
    for (var i = 0; i < 24; i++) {
      await shelf.seed('Doc $i', daysAgo: i);
    }
    await pumpLibrary(tester, shelf.store);
    await tester.tap(find.byType(TextField));
    await tester.pump();
    expect(tester.testTextInput.isVisible, true);
    await tester.drag(find.text('Doc 3'), const Offset(0, -200));
    await tester.pump();
    expect(tester.testTextInput.isVisible, false);
  });

  testWidgets('back leaves once the last document is deleted mid-search', (
    tester,
  ) async {
    final shelf = Shelf();
    await shelf.seed('Taxes', daysAgo: 1);
    await pumpLibrary(tester, shelf.store);
    final platform = recordPlatform(tester);
    await tester.enterText(find.byType(TextField), 'tax');
    await tester.pump();
    await tester.longPress(find.text('Taxes'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(TextButton, 'Delete'));
    await tester.pumpAndSettle();
    expect(find.text('Scan your first page'), findsOneWidget);
    await tester.binding.handlePopRoute();
    expect(platform, contains('SystemNavigator.pop'));
  });

  testWidgets('typing at large text hides the title to make room', (
    tester,
  ) async {
    final shelf = Shelf();
    for (var i = 0; i < 6; i++) {
      await shelf.seed('Doc $i', daysAgo: i);
    }
    await pumpLibrary(tester, shelf.store, width: 320, textScale: 2);
    await tester.tap(find.byType(TextField));
    await tester.pump();
    tester.view.physicalSize =
        const Size(320, 568) * tester.view.devicePixelRatio;
    tester.view.viewInsets = FakeViewPadding(
      bottom: 320 * tester.view.devicePixelRatio,
    );
    await tester.pump();
    expect(tester.takeException(), isNull);
    expect(find.text('Your scans'), findsNothing);
    expect(
      tester.getSize(find.byType(CustomScrollView)).height,
      greaterThanOrEqualTo(140),
    );
  });

  testWidgets('a new scan shows after the searched-for last one is deleted', (
    tester,
  ) async {
    final shelf = Shelf();
    final taxes = await shelf.seed('Taxes', daysAgo: 1);
    await pumpLibrary(tester, shelf.store);
    await tester.enterText(find.byType(TextField), 'tax');
    await tester.pump();
    await shelf.store.delete(taxes.id);
    await tester.pump();
    await shelf.store.create(name: 'Lease');
    await tester.pump();
    expect(find.textContaining('No documents match'), findsNothing);
    expect(find.text('Lease'), findsWidgets);
  });

  testWidgets('back leaves from the load error even with a search typed', (
    tester,
  ) async {
    final store = FailingStore()..failing = false;
    await store.create(name: 'Taxes');
    await pumpLibrary(tester, store);
    final platform = recordPlatform(tester);
    await tester.enterText(find.byType(TextField), 'tax');
    await tester.pump();
    store.failing = true;
    await store.create(name: 'Lease');
    await tester.pump();
    expect(find.text("Couldn't load your scans"), findsOneWidget);
    await tester.binding.handlePopRoute();
    expect(platform, contains('SystemNavigator.pop'));
  });

  testWidgets('the rename keyboard keeps the title and bottom bar', (
    tester,
  ) async {
    final shelf = Shelf();
    await shelf.seed('Taxes', daysAgo: 1);
    await pumpLibrary(tester, shelf.store);
    await tester.longPress(find.text('Taxes'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Rename'));
    await tester.pumpAndSettle();
    tester.view.viewInsets = FakeViewPadding(
      bottom: 300 * tester.view.devicePixelRatio,
    );
    await tester.pump();
    expect(find.text('Your scans'), findsOneWidget);
    expect(find.text('Scan a page'), findsOneWidget);
  });

  testWidgets('320 x 568 at scale 2.0 fits without the keyboard', (
    tester,
  ) async {
    final shelf = Shelf();
    for (var i = 0; i < 6; i++) {
      await shelf.seed('Doc $i', daysAgo: i);
    }
    await pumpLibrary(
      tester,
      shelf.store,
      width: 320,
      height: 568,
      textScale: 2,
    );
    expect(tester.takeException(), isNull);
  });
}
