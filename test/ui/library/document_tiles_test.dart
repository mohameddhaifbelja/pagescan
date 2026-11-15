import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pagescan/core/model/scan_document.dart';
import 'package:pagescan/ui/library/document_tiles.dart';

import '../widgets/host.dart';
import 'seed.dart';

Future<List<String>> pumpTile(
  WidgetTester tester,
  Widget Function(DocumentAction open, DocumentAction actions) build, {
  double width = 342,
  double textScale = 1,
}) async {
  final calls = <String>[];
  tester.view.physicalSize = Size(width, 844) * tester.view.devicePixelRatio;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    host(
      MediaQuery.withClampedTextScaling(
        minScaleFactor: textScale,
        maxScaleFactor: textScale,
        child: SizedBox(
          width: width,
          child: build(
            (d) => calls.add('open ${d.name}'),
            (d) => calls.add('actions ${d.name}'),
          ),
        ),
      ),
    ),
  );
  return calls;
}

void main() {
  late ScanDocument receipt;

  setUp(() async {
    final shelf = Shelf();
    receipt = await shelf.seed('Pharmacy receipt', daysAgo: 1);
  });

  testWidgets('a grid tile reads as name, pages and date', (tester) async {
    final calls = await pumpTile(
      tester,
      (open, actions) => DocumentTile(
        document: receipt,
        now: now,
        onOpen: open,
        onActions: actions,
      ),
    );
    expect(find.text('Yesterday · 1 page'), findsOneWidget);
    final node = tester.getSemantics(find.byType(DocumentTile));
    expect(node.mergeAllDescendantsIntoThisNode, true);
    final data = node.getSemanticsData();
    expect(data.label, 'Pharmacy receipt, 1 page, yesterday');
    expect(
      data.customSemanticsActionIds,
      contains(
        CustomSemanticsAction.getIdentifier(
          const CustomSemanticsAction.overridingAction(
            hint: 'Rename or delete',
            action: SemanticsAction.longPress,
          ),
        ),
      ),
    );
    expect(data.hasAction(SemanticsAction.tap), true);
    await tester.tap(find.text('Pharmacy receipt'));
    await tester.longPress(find.text('Pharmacy receipt'));
    expect(calls, ['open Pharmacy receipt', 'actions Pharmacy receipt']);
  });

  testWidgets('a grid tile name gets two lines', (tester) async {
    await pumpTile(
      tester,
      (open, actions) => DocumentTile(
        document: receipt,
        now: now,
        onOpen: open,
        onActions: actions,
      ),
    );
    expect(tester.widget<Text>(find.text('Pharmacy receipt')).maxLines, 2);
  });

  Future<List<ScanDocument>> pumpGrid(
    WidgetTester tester, {
    double textScale = 1,
  }) async {
    final shelf = Shelf();
    final docs = [
      for (var i = 0; i < 4; i++) await shelf.seed('Doc $i', daysAgo: i),
    ];
    await pumpTile(
      tester,
      textScale: textScale,
      (open, actions) => SizedBox(
        height: 600,
        child: CustomScrollView(
          slivers: [
            DocumentGrid(
              documents: docs,
              now: now,
              onOpen: open,
              onActions: actions,
            ),
          ],
        ),
      ),
    );
    return docs;
  }

  testWidgets('large text puts two documents in a row', (tester) async {
    await pumpGrid(tester, textScale: 2);
    Offset at(String name) => tester.getTopLeft(find.text(name));
    expect(at('Doc 1').dy, at('Doc 0').dy);
    expect(at('Doc 2').dy, greaterThan(at('Doc 0').dy));
    expect(at('Doc 2').dx, at('Doc 0').dx);
  });

  testWidgets('the grid puts three documents in a row', (tester) async {
    await pumpGrid(tester);
    Offset at(String name) => tester.getTopLeft(find.text(name));
    expect(at('Doc 1').dy, at('Doc 0').dy);
    expect(at('Doc 2').dy, at('Doc 0').dy);
    expect(at('Doc 1').dx, greaterThan(at('Doc 0').dx));
    expect(at('Doc 3').dy, greaterThan(at('Doc 0').dy));
    expect(at('Doc 3').dx, at('Doc 0').dx);
  });
}
