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

    testWidgets('Custom asks for millimetres and reports the size', (
      tester,
    ) async {
      final changes = await pumpField(tester);

      await choose(tester, 'Custom');
      await tester.enterText(find.byKey(const Key('custom-width')), '100');
      await tester.enterText(find.byKey(const Key('custom-height')), '150,5');
      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();

      expect(changes, [FixedPageSize(CustomPageSize(100, 150.5))]);
    });

    testWidgets('cancelling Custom reports nothing', (tester) async {
      final changes = await pumpField(tester);

      await choose(tester, 'Custom');
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();

      expect(changes, isEmpty);
      expect(find.text('Auto'), findsOneWidget);
    });

    testWidgets('a custom size shows whole millimetres', (tester) async {
      await pumpField(
        tester,
        value: FixedPageSize(CustomPageSize(215.9, 279.4)),
      );

      expect(find.text('216 × 279'), findsOneWidget);
    });

    // 134 and 160 px are the field's two-column widths at 360 and 412 px; a custom size always stacks, which gives it 240 px at 320 px.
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

    /// Opens the sheet on a 320 x 568 phone at text scale 2 with a status bar [top] px tall.
    Future<void> openOnShortPhone(WidgetTester tester, double top) async {
      await tester.runAsync(loadAppFont);
      tester.view
        ..physicalSize = const Size(320, 568)
        ..devicePixelRatio = 1
        ..padding = FakeViewPadding(top: top, bottom: 48);
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await pumpField(tester);

      await tester.tap(find.bySemanticsLabel(RegExp('^Page size')));
      await tester.pumpAndSettle();
    }

    testWidgets('on a short phone at text scale 2 the title is below a tall '
        'status bar', (tester) async {
      await openOnShortPhone(tester, 48);

      expect(
        tester.getRect(find.text('Page size')).top,
        greaterThanOrEqualTo(48),
      );
    });

    testWidgets('on a short phone at text scale 2 the choices scroll', (
      tester,
    ) async {
      await openOnShortPhone(tester, 24);

      expect(tester.takeException(), isNull);
      for (final option in ['Auto', 'Custom']) {
        final tile = find.widgetWithText(ListTile, option);
        await tester.ensureVisible(tile);
        await tester.pump();
        expect(tile.hitTestable(), findsOneWidget);
        expect(tester.getRect(tile).top, greaterThanOrEqualTo(24));
        expect(tester.getRect(tile).bottom, lessThanOrEqualTo(568 - 48));
      }
    });
  });
}
