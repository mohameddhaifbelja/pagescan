import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'library_host.dart';

Future<Shelf> seeded() async {
  final shelf = Shelf();
  await shelf.seed('Car insurance', pages: 3, daysAgo: 4);
  await shelf.seed('Scarf receipt', daysAgo: 2);
  await shelf.seed('Payslip', daysAgo: 1);
  await shelf.seed('Rent contract', pages: 5, finished: false);
  return shelf;
}

Finder get searchField => find.byType(TextField);

void main() {
  testWidgets('typing filters by name, ignoring case', (tester) async {
    await pumpLibrary(tester, (await seeded()).store);
    await tester.enterText(searchField, 'CAR');
    await tester.pump();
    expect(find.text('Results'), findsOneWidget);
    expect(find.text('2 documents'), findsOneWidget);
    expect(find.text('Car insurance'), findsOneWidget);
    expect(find.text('Scarf receipt'), findsOneWidget);
    expect(find.text('Payslip'), findsNothing);
    expect(find.text('Pick up where you left off'), findsNothing);
  });

  testWidgets('a focused empty search shows every document, latest first', (
    tester,
  ) async {
    await pumpLibrary(tester, (await seeded()).store);
    await tester.tap(searchField);
    await tester.pump();
    expect(find.text('Pick up where you left off'), findsNothing);
    expect(find.text('Recent'), findsOneWidget);
    expect(find.text('4 documents'), findsOneWidget);
    final x = [
      for (final name in ['Rent contract', 'Payslip', 'Scarf receipt'])
        tester.getTopLeft(find.text(name)).dx,
    ];
    expect(x, orderedEquals([...x]..sort()));
  });

  testWidgets('no matches says so with the query', (tester) async {
    await pumpLibrary(tester, (await seeded()).store);
    await tester.enterText(searchField, 'passport');
    await tester.pump();
    expect(find.text('No documents match “passport”'), findsOneWidget);
    expect(find.text('0 documents'), findsOneWidget);
  });

  testWidgets('clearing the search brings the draft card back', (tester) async {
    await pumpLibrary(tester, (await seeded()).store);
    await tester.enterText(searchField, 'pay');
    await tester.pump();
    await tester.enterText(searchField, '');
    FocusManager.instance.primaryFocus!.unfocus();
    await tester.pump();
    expect(find.text('Pick up where you left off'), findsOneWidget);
  });

  testWidgets('long-press rename updates the library through the store', (
    tester,
  ) async {
    final shelf = await seeded();
    await pumpLibrary(tester, shelf.store);
    await tester.longPress(find.text('Payslip'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Rename'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).last, ' October payslip ');
    await tester.tap(find.widgetWithText(TextButton, 'Rename'));
    await tester.pumpAndSettle();
    expect(find.text('October payslip'), findsOneWidget);
    expect(find.text('Payslip'), findsNothing);
  });

  testWidgets('long-press delete removes the document from the library', (
    tester,
  ) async {
    final shelf = await seeded();
    await pumpLibrary(tester, shelf.store);
    await tester.longPress(find.text('Rent contract'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(TextButton, 'Delete'));
    await tester.pumpAndSettle();
    expect(find.text('Rent contract'), findsNothing);
    expect(find.text('Pick up where you left off'), findsNothing);
    expect(find.text('3 documents'), findsOneWidget);
  });
}
