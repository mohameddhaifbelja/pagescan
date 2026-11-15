import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pagescan/ui/export/bar_layout.dart';

const lead = Key('lead');
const fill = Key('fill');
const bar = Key('bar');

Future<void> pumpRow(WidgetTester tester, double width) => tester.pumpWidget(
  Center(
    child: SizedBox(
      width: width,
      child: FitRow(
        spacing: 12,
        lead: const SizedBox(key: lead, width: 100, height: 40),
        fill: const SizedBox(key: fill, width: 80, height: 56),
      ),
    ),
  ),
);

Future<void> pumpBar(WidgetTester tester, double height) => tester.pumpWidget(
  MaterialApp(
    home: Align(
      alignment: Alignment.topCenter,
      child: SizedBox(
        height: height,
        child: const PinnedBar(
          minBody: 200,
          body: SizedBox(height: 1000),
          bar: SizedBox(key: bar, height: 100),
        ),
      ),
    ),
  ),
);

void main() {
  testWidgets('fill takes the rest of the row beside lead', (tester) async {
    await pumpRow(tester, 300);

    final row = tester.getRect(find.byType(FitRow));
    expect(row.height, 56);
    expect(
      tester.getRect(find.byKey(lead)),
      Rect.fromLTWH(row.left, row.top + 8, 100, 40),
    );
    expect(
      tester.getRect(find.byKey(fill)),
      Rect.fromLTWH(row.left + 112, row.top, 188, 56),
    );
  });

  testWidgets('fill goes under lead when its least width no longer fits', (
    tester,
  ) async {
    await pumpRow(tester, 300);
    await pumpRow(tester, 191);

    final row = tester.getRect(find.byType(FitRow));
    expect(
      tester.getRect(find.byKey(lead)),
      Rect.fromLTWH(row.left, row.top, 191, 40),
    );
    expect(
      tester.getRect(find.byKey(fill)),
      Rect.fromLTWH(row.left, row.top + 52, 191, 56),
    );

    await pumpRow(tester, 192);
    expect(tester.getSize(find.byType(FitRow)).height, 56);
  });

  testWidgets('the bar stays at the bottom while the body keeps its minimum', (
    tester,
  ) async {
    await pumpBar(tester, 300);
    expect(tester.getRect(find.byKey(bar)).bottom, 300);

    await tester.drag(find.byType(PinnedBar), const Offset(0, -400));
    await tester.pump();
    expect(tester.getRect(find.byKey(bar)).bottom, 300);
  });

  testWidgets('with less room for the body, body and bar scroll as one', (
    tester,
  ) async {
    await pumpBar(tester, 299);
    expect(tester.getRect(find.byKey(bar)).top, 1000);

    await tester.drag(find.byType(PinnedBar), const Offset(0, -2000));
    await tester.pump();
    expect(tester.getRect(find.byKey(bar)).bottom, moreOrLessEquals(299));
  });
}
