import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pagescan/core/model/page_size.dart';
import 'package:pagescan/ui/widgets/custom_page_size_dialog.dart';

import '../app_font.dart';
import 'host.dart';

/// Opens the dialog from [initial] and collects what it returns.
Future<List<CustomPageSize?>> open(
  WidgetTester tester, {
  PageSize initial = const A4(),
}) async {
  final results = <CustomPageSize?>[];
  await tester.pumpWidget(
    host(
      Builder(
        builder: (context) => TextButton(
          onPressed: () async => results.add(
            await showCustomPageSizeDialog(context, initial: initial),
          ),
          child: const Text('open'),
        ),
      ),
    ),
  );
  await tester.tap(find.text('open'));
  await tester.pumpAndSettle();
  return results;
}

void main() {
  testWidgets('starts from the initial size and refuses zero', (tester) async {
    final results = await open(tester);
    expect(find.widgetWithText(TextFormField, '210'), findsOneWidget);
    expect(find.widgetWithText(TextFormField, '297'), findsOneWidget);

    await tester.enterText(find.byKey(const Key('custom-width')), '0');
    await tester.tap(find.text('OK'));
    await tester.pump();

    expect(find.text('Enter 1 to 1000 mm'), findsOneWidget);
    expect(results, isEmpty);
  });

  testWidgets('returns the size typed, accepting a decimal comma', (
    tester,
  ) async {
    final results = await open(tester, initial: const Letter());

    await tester.enterText(find.byKey(const Key('custom-width')), '100,5');
    await tester.enterText(find.byKey(const Key('custom-height')), '150');
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();

    expect(results, [CustomPageSize(100.5, 150)]);
  });

  testWidgets('accepts 1000 mm and refuses 1001', (tester) async {
    final results = await open(tester);

    await tester.enterText(find.byKey(const Key('custom-width')), '1001');
    await tester.tap(find.text('OK'));
    await tester.pump();
    expect(find.text('Enter 1 to 1000 mm'), findsOneWidget);
    expect(results, isEmpty);

    await tester.enterText(find.byKey(const Key('custom-width')), '1000');
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
    expect(results, [CustomPageSize(1000, 297)]);
  });

  testWidgets('cancel returns nothing', (tester) async {
    final results = await open(tester);

    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();

    expect(results, [null]);
  });

  group('with the real font and the keyboard up', () {
    setUpAll(loadAppFont);

    for (final width in phoneWidths) {
      for (final scale in textScales) {
        testWidgets('at $width px, text scale $scale, nothing is cut', (
          tester,
        ) async {
          phone(tester, width: width, textScale: scale);
          tester.view.viewInsets = const FakeViewPadding(bottom: 280);
          await open(tester);

          await tester.enterText(find.byKey(const Key('custom-width')), '0');
          await tester.tap(find.text('OK'));
          await tester.pump();

          await expectNothingCut(tester);
          for (final button in ['Cancel', 'OK']) {
            final tap = find.ancestor(
              of: find.text(button),
              matching: find.byType(TextButton),
            );
            expect(tester.getSize(tap).height, greaterThanOrEqualTo(48));
          }
        });
      }
    }
  });
}
