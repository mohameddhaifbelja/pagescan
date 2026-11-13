import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pagescan/core/model/scan_document.dart';
import 'package:pagescan/ui/library/document_tiles.dart';

import '../widgets/host.dart';
import 'seed.dart';

Future<List<String>> pumpTile(
  WidgetTester tester,
  Widget Function(DocumentAction open, DocumentAction actions) build,
) async {
  final calls = <String>[];
  await tester.pumpWidget(
    host(
      SizedBox(
        width: 342,
        child: build(
          (d) => calls.add('open ${d.name}'),
          (d) => calls.add('actions ${d.name}'),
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
        'Pick up where you left off, Rent contract, 5 pages, today',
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
    expect(node.label, 'Pharmacy receipt, 1 page, yesterday');
    expect(node.childrenCount, 0, reason: 'one screen-reader stop per tile');
    await tester.tap(find.text('Pharmacy receipt'));
    await tester.longPress(find.text('Pharmacy receipt'));
    expect(calls, ['open Pharmacy receipt', 'actions Pharmacy receipt']);
  });

  testWidgets('the grid puts three documents in a row', (tester) async {
    final shelf = Shelf();
    final docs = [
      for (var i = 0; i < 4; i++) await shelf.seed('Doc $i', daysAgo: i),
    ];
    await pumpTile(
      tester,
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
    Offset at(String name) => tester.getTopLeft(find.text(name));
    expect(at('Doc 1').dy, at('Doc 0').dy);
    expect(at('Doc 2').dy, at('Doc 0').dy);
    expect(at('Doc 1').dx, greaterThan(at('Doc 0').dx));
    expect(at('Doc 3').dy, greaterThan(at('Doc 0').dy));
    expect(at('Doc 3').dx, at('Doc 0').dx);
  });
}
