import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pagescan/core/model/page_size.dart';
import 'package:pagescan/core/model/page_size_choice.dart';
import 'package:pagescan/ui/export/page_size_field.dart';

import '../widgets/host.dart';
import 'app_font.dart';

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

    testWidgets('a custom size shows its millimetres', (tester) async {
      await pumpField(tester, value: FixedPageSize(CustomPageSize(100, 150.5)));

      expect(find.text('100 × 150.5 mm'), findsOneWidget);
    });

    testWidgets('large text stays on one line inside the field', (
      tester,
    ) async {
      await loadAppFont();
      await tester.pumpWidget(
        MediaQuery(
          data: const MediaQueryData(textScaler: TextScaler.linear(2)),
          child: host(
            SizedBox(
              width: 114,
              child: PageSizeField(
                value: FixedPageSize(CustomPageSize(100, 150)),
                onChanged: (_) {},
              ),
            ),
          ),
        ),
      );

      final p = tester.renderObject<RenderParagraph>(find.text('100 × 150 mm'));
      expect(p.getMaxIntrinsicHeight(p.size.width), lessThanOrEqualTo(48));
      expect(
        p.getMaxIntrinsicHeight(p.size.width),
        lessThanOrEqualTo(p.size.height + 0.5),
      );
    });
  });
}
