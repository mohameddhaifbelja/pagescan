import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pagescan/core/model/scan_document.dart';
import 'package:pagescan/testing/fakes.dart';

import 'library_host.dart';

class FailingStore extends InMemoryDocumentStore {
  var failing = true;

  @override
  Future<List<ScanDocument>> list() async {
    if (failing) throw const FileSystemException('unreadable', '/docs');
    return super.list();
  }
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
        scrollable: find.descendant(
          of: find.byType(CustomScrollView),
          matching: find.byType(Scrollable),
        ),
      );
      expect(tester.takeException(), isNull);
      expect(name(long).maxLines, 2);
      expect(name(long).overflow, TextOverflow.ellipsis);
    });
  }
}
