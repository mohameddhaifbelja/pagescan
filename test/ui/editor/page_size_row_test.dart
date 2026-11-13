import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pagescan/core/model/page_size.dart';
import 'package:pagescan/core/model/page_size_choice.dart';
import 'package:pagescan/ui/editor/page_size_row.dart';

Future<List<PageSizeChoice>> pumpRow(
  WidgetTester tester,
  PageSizeChoice value,
) async {
  final picked = <PageSizeChoice>[];
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: PageSizeRow(value: value, onChanged: picked.add),
      ),
    ),
  );
  return picked;
}

void main() {
  testWidgets('picks Auto, A4 and Letter directly', (tester) async {
    final picked = await pumpRow(tester, const FixedPageSize(A4()));
    for (final label in ['Auto', 'A4', 'Letter']) {
      await tester.tap(find.text(label));
    }
    expect(picked, const [
      AutoPageSize(),
      FixedPageSize(A4()),
      FixedPageSize(Letter()),
    ]);
  });

  testWidgets('shows a custom size on its chip', (tester) async {
    await pumpRow(tester, FixedPageSize(CustomPageSize(100.5, 150)));
    expect(find.text('100.5 × 150'), findsOneWidget);
    expect(find.text('Custom'), findsNothing);
  });

  testWidgets('Custom asks for millimetres, starting from the current size', (
    tester,
  ) async {
    final picked = await pumpRow(tester, const AutoPageSize());
    await tester.tap(find.text('Custom'));
    await tester.pumpAndSettle();
    expect(find.widgetWithText(TextFormField, '210'), findsOneWidget);
    expect(find.widgetWithText(TextFormField, '297'), findsOneWidget);

    await tester.enterText(find.byKey(const Key('custom-width')), '0');
    await tester.tap(find.text('OK'));
    await tester.pump();
    expect(find.text('Enter 1 to 1000 mm'), findsOneWidget);
    expect(picked, isEmpty);

    await tester.enterText(find.byKey(const Key('custom-width')), '100,5');
    await tester.enterText(find.byKey(const Key('custom-height')), '150');
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
    expect(picked, [FixedPageSize(CustomPageSize(100.5, 150))]);
  });

  testWidgets('cancelling the dialog keeps the size', (tester) async {
    final picked = await pumpRow(tester, const FixedPageSize(Letter()));
    await tester.tap(find.text('Custom'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(picked, isEmpty);
  });
}
