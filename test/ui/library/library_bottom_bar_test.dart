import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pagescan/ui/library/library_bottom_bar.dart';

import '../widgets/host.dart';

Future<List<String>> pumpBar(
  WidgetTester tester, {
  double textScale = 1,
}) async {
  final calls = <String>[];
  tester.view.physicalSize = Size(600, 844) * tester.view.devicePixelRatio;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    host(
      MediaQuery.withClampedTextScaling(
        minScaleFactor: textScale,
        maxScaleFactor: textScale,
        child: SizedBox(
          width: 600,
          child: LibraryBottomBar(
            onScan: () => calls.add('scan'),
            onImport: () => calls.add('import'),
          ),
        ),
      ),
    ),
  );
  return calls;
}

double widthOf(WidgetTester tester, String label) => tester
    .getSize(
      find.ancestor(of: find.text(label), matching: find.byType(InkWell)),
    )
    .width;

void main() {
  testWidgets('import sits beside a wider scan button', (tester) async {
    final calls = await pumpBar(tester);
    expect(
      tester.getTopLeft(find.text('Import')).dy,
      tester.getTopLeft(find.text('Scan a page')).dy,
    );
    expect(
      widthOf(tester, 'Scan a page'),
      greaterThan(widthOf(tester, 'Import')),
    );
    await tester.tap(find.text('Import'));
    await tester.tap(find.text('Scan a page'));
    expect(calls, ['import', 'scan']);
  });

  testWidgets('large text stacks both buttons at full width', (tester) async {
    await pumpBar(tester, textScale: 2);
    expect(tester.takeException(), isNull);
    expect(widthOf(tester, 'Scan a page'), 600 - 48);
    expect(widthOf(tester, 'Import'), 600 - 48);
    expect(
      tester.getTopLeft(find.text('Import')).dy,
      greaterThan(tester.getTopLeft(find.text('Scan a page')).dy),
    );
  });
}
