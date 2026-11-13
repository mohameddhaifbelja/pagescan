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
  late ScanDocument rent;
  late ScanDocument receipt;

  setUp(() async {
    final shelf = Shelf();
    receipt = await shelf.seed('Pharmacy receipt', daysAgo: 1);
    rent = await shelf.seed('Rent contract', pages: 5, finished: false);
  });

  testWidgets('the continue card shows the draft and opens it', (tester) async {
    final calls = await pumpTile(
      tester,
      (open, actions) => ContinueCard(
        document: rent,
        now: now,
        onOpen: open,
        onActions: actions,
      ),
    );
    expect(find.text('Draft · 5 pages · today'), findsOneWidget);
    expect(
      find.bySemanticsLabel(
        'Continue your draft, Rent contract, 5 pages, today',
      ),
      findsOneWidget,
    );
    await tester.tap(find.text('Rent contract'));
    await tester.longPress(find.text('Rent contract'));
    expect(calls, ['open Rent contract', 'actions Rent contract']);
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

  testWidgets('the card label fits one line and names get two', (tester) async {
    await pumpTile(
      tester,
      width: 358,
      (open, actions) => ContinueCard(
        document: rent,
        now: now,
        onOpen: open,
        onActions: actions,
      ),
    );
    final label = tester.widget<Text>(find.text('Continue your draft'));
    expect(label.maxLines, 1);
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

  testWidgets('large text puts the card stack above a wide name', (
    tester,
  ) async {
    await pumpTile(
      tester,
      width: 320,
      textScale: 2,
      (open, actions) => ContinueCard(
        document: rent,
        now: now,
        onOpen: open,
        onActions: actions,
      ),
    );
    expect(tester.takeException(), isNull);
    expect(find.byIcon(Icons.arrow_forward), findsNothing);
    expect(
      tester.getSize(find.text('Rent contract')).width,
      greaterThanOrEqualTo(320 / 2),
    );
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
