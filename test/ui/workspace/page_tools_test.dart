import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pagescan/core/model/doc_page.dart';
import 'package:pagescan/ui/workspace/page_tools.dart';

import '../widgets/host.dart';
import '../app_font.dart';
import 'fakes.dart';

void main() {
  late Directory dir;
  late List<String> calls;

  setUp(() {
    dir = Directory.systemTemp.createTempSync('page_tools_test');
    calls = [];
  });

  tearDown(() => dir.deleteSync(recursive: true));

  Future<void> pumpTools(WidgetTester tester, DocPage page) =>
      tester.pumpWidget(
        host(
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: PageTools(
              page: page,
              onCorners: () => calls.add('corners'),
              onRetake: () => calls.add('retake'),
              onTurnLeft: () => calls.add('left'),
              onTurnRight: () => calls.add('right'),
              onAddAfter: () => calls.add('add'),
              onDelete: () => calls.add('delete'),
            ),
          ),
        ),
      );

  testWidgets('each tool calls back', (tester) async {
    await pumpTools(tester, realPage(dir, 'a'));

    for (final label in [
      'Corners',
      'Retake',
      'Turn left',
      'Turn right',
      'Add after',
      'Delete',
    ]) {
      await tester.tap(find.text(label));
    }

    expect(calls, ['corners', 'retake', 'left', 'right', 'add', 'delete']);
  });

  testWidgets('corners without the original photo are disabled and say why', (
    tester,
  ) async {
    await pumpTools(tester, realPage(dir, 'a', withOriginal: false));

    await tester.tap(find.text('Corners'));
    await tester.pump(const Duration(seconds: 1));

    expect(calls, isEmpty);
    expect(find.text(cornersUnavailable), findsOneWidget);
    await tester.pumpAndSettle(const Duration(seconds: 2));
  });

  const tools = [
    'Corners',
    'Retake',
    'Turn left',
    'Turn right',
    'Add after',
    'Delete',
  ];

  testWidgets('at large text the tools wrap to two rows, in full', (
    tester,
  ) async {
    await loadAppFont();
    phone(tester, width: 320, textScale: 2);
    await pumpTools(tester, realPage(dir, 'a'));

    expect(tester.takeException(), isNull);
    expectWhole(tester, tools);
    double y(String label) => tester.getCenter(find.text(label)).dy;
    expect(y('Turn left'), y('Corners'));
    expect(y('Turn right'), greaterThan(y('Corners')));
    await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
  });

  for (final (width, scale) in [
    for (final width in [320.0, 360.0, 393.0, 412.0])
      for (final scale in [1.0, 1.15, 1.3, 1.5, 2.0]) (width, scale),
  ]) {
    testWidgets('every label shows in full at $width px, text scale $scale', (
      tester,
    ) async {
      await loadAppFont();
      phone(tester, width: width, textScale: scale);
      await pumpTools(tester, realPage(dir, 'a'));

      expect(tester.takeException(), isNull);
      expectWhole(tester, tools);
    });
  }
}
