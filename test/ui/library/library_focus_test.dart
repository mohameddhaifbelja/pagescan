import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pagescan/ui/library/library_screen.dart';
import 'package:pagescan/ui/theme/app_theme.dart';

import 'library_host.dart';

/// Shows the library under a real Navigator whose callbacks push a page.
Future<void> pumpNavigable(WidgetTester tester, Shelf shelf) async {
  final navigator = GlobalKey<NavigatorState>();
  void push(String name) => navigator.currentState!.push(
    MaterialPageRoute<void>(
      builder: (_) => Scaffold(appBar: AppBar(), body: Text(name)),
    ),
  );
  await tester.pumpWidget(
    MaterialApp(
      navigatorKey: navigator,
      theme: AppTheme.light,
      home: LibraryScreen(
        store: shelf.store,
        clock: () => now,
        onScan: () => push('camera'),
        onImport: () => push('import'),
        onOpenDocument: (id) => push('document'),
        onSettings: () => push('settings'),
      ),
    ),
  );
  await tester.pump();
}

bool searchFocused(WidgetTester tester) =>
    tester.widget<TextField>(find.byType(TextField)).focusNode!.hasFocus;

Future<void> tapThenBack(WidgetTester tester, Finder target) async {
  await tester.tap(target);
  await tester.pumpAndSettle();
  await tester.pageBack();
}

void main() {
  for (final (action, leaveAndReturn)
      in <(String, Future<void> Function(WidgetTester))>[
        ('opening a document', (t) => tapThenBack(t, find.text('Taxes'))),
        ('scanning', (t) => tapThenBack(t, find.text('Scan a page'))),
        ('importing', (t) => tapThenBack(t, find.text('Import'))),
        ('opening settings', (t) => tapThenBack(t, find.byIcon(Icons.tune))),
        (
          'dismissing the document actions',
          (t) async {
            await t.longPress(find.text('Taxes'));
            await t.pumpAndSettle();
            expect(find.text('Rename'), findsOneWidget);
            await t.tapAt(const Offset(8, 8));
          },
        ),
      ]) {
    testWidgets('coming back after $action leaves the search unfocused', (
      tester,
    ) async {
      final shelf = Shelf();
      await shelf.seed('Taxes', daysAgo: 1);
      await pumpNavigable(tester, shelf);
      await tester.tap(find.byType(TextField));
      await tester.pump();
      expect(searchFocused(tester), isTrue);
      await leaveAndReturn(tester);
      await tester.pumpAndSettle();
      expect(searchFocused(tester), isFalse);
      expect(tester.testTextInput.isVisible, isFalse);
      expect(find.text('Your scans'), findsOneWidget);
    });
  }

  testWidgets(
    'coming back after opening a result keeps the query and results',
    (tester) async {
      final shelf = Shelf();
      await shelf.seed('Taxes', daysAgo: 1);
      await pumpNavigable(tester, shelf);
      await tester.enterText(find.byType(TextField), 'tax');
      await tester.pump();
      await tapThenBack(tester, find.text('Taxes'));
      await tester.pumpAndSettle();
      final field = tester.widget<TextField>(find.byType(TextField));
      expect(field.controller!.text, 'tax');
      expect(find.text('Results'), findsOneWidget);
      expect(find.text('Taxes'), findsOneWidget);
    },
  );
}
