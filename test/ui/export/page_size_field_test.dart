import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pagescan/core/model/page_size.dart';
import 'package:pagescan/core/model/page_size_choice.dart';
import 'package:pagescan/ui/export/page_size_field.dart';

import '../widgets/host.dart';
import '../app_font.dart';

Future<List<PageSizeChoice>> pumpField(
  WidgetTester tester, {
  PageSizeChoice value = const AutoPageSize(),
}) async {
  final changes = <PageSizeChoice>[];
  await tester.pumpWidget(
    host(
      SizedBox(
        width: 160,
        child: PageSizeField(value: value, onChanged: changes.add),
      ),
    ),
  );
  return changes;
}

Future<void> choose(WidgetTester tester, String option) async {
  await tester.tap(find.bySemanticsLabel(RegExp('^Page size')));
  await tester.pumpAndSettle();
  await tester.tap(find.text(option).last);
  await tester.pumpAndSettle();
}

void main() {
  group('page size field', () {
    testWidgets('shows the current choice', (tester) async {
      await pumpField(tester, value: const FixedPageSize(Letter()));

      expect(find.text('Letter'), findsOneWidget);
    });

    testWidgets('picking A4 reports it', (tester) async {
      final changes = await pumpField(tester);

      await choose(tester, 'A4');

      expect(changes, [const FixedPageSize(A4())]);
    });

    testWidgets('picking the current choice reports nothing', (tester) async {
      final changes = await pumpField(tester);

      await choose(tester, 'Auto');

      expect(changes, isEmpty);
    });

    testWidgets('Custom asks for millimetres and refuses zero', (tester) async {
      final changes = await pumpField(tester);

      await choose(tester, 'Custom');
      await tester.enterText(find.widgetWithText(TextField, 'Width (mm)'), '0');
      await tester.pump();
      expect(
        tester
            .widget<TextButton>(find.widgetWithText(TextButton, 'Use size'))
            .onPressed,
        isNull,
      );

      await tester.enterText(
        find.widgetWithText(TextField, 'Width (mm)'),
        '100',
      );
      await tester.enterText(
        find.widgetWithText(TextField, 'Height (mm)'),
        '150,5',
      );
      await tester.pump();
      await tester.tap(find.text('Use size'));
      await tester.pumpAndSettle();

      expect(changes, [FixedPageSize(CustomPageSize(100, 150.5))]);
    });

    testWidgets('a custom size shows whole millimetres', (tester) async {
      await pumpField(
        tester,
        value: FixedPageSize(CustomPageSize(215.9, 279.4)),
      );

      expect(find.text('216 × 279'), findsOneWidget);
    });

    // Field widths in the review screen: two columns at 360 and 412 px, stacked at 320 px with large text.
    for (final (width, scale) in [(134.0, 1.0), (160.0, 1.0), (240.0, 2.0)]) {
      testWidgets('a custom size reads in full in $width px at scale $scale', (
        tester,
      ) async {
        await loadAppFont();
        await tester.pumpWidget(
          MediaQuery(
            data: MediaQueryData(textScaler: TextScaler.linear(scale)),
            child: host(
              SizedBox(
                width: width,
                child: PageSizeField(
                  value: FixedPageSize(CustomPageSize(215.9, 279.4)),
                  onChanged: (_) {},
                ),
              ),
            ),
          ),
        );

        final p = tester.renderObject<RenderParagraph>(find.text('216 × 279'));
        expect(p.didExceedMaxLines, isFalse);
      });
    }
  });
}
