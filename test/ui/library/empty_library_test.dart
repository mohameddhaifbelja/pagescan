import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pagescan/ui/library/empty_library.dart';
import 'package:pagescan/ui/library/page_thumbnail.dart';
import 'package:pagescan/ui/theme/tokens.dart';
import 'package:pagescan/ui/theme/app_theme.dart';

import '../widgets/host.dart';

Future<List<String>> pumpEmpty(
  WidgetTester tester, {
  double width = 390,
  double height = 844,
  double textScale = 1,
}) async {
  tester.view.physicalSize = Size(width, height) * tester.view.devicePixelRatio;
  addTearDown(tester.view.reset);
  final calls = <String>[];
  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.light,
      home: MediaQuery.withClampedTextScaling(
        minScaleFactor: textScale,
        maxScaleFactor: textScale,
        child: Scaffold(
          body: EmptyLibrary(
            onScan: () => calls.add('scan'),
            onImport: () => calls.add('import'),
          ),
        ),
      ),
    ),
  );
  return calls;
}

void main() {
  testWidgets('explains scanning and offers scan and import', (tester) async {
    final calls = await pumpEmpty(tester);
    expect(find.text('Scan your first page'), findsOneWidget);
    expect(
      find.text(
        'Point the camera at any paper. The edges are found for you, '
        'and the page comes out flat and ready to share.',
      ),
      findsOneWidget,
    );
    for (final step in ['1 Shoot', '2 Adjust', '3 Share as PDF']) {
      expect(find.text(step), findsOneWidget);
    }
    await tester.tap(find.text('Scan a page'));
    await tester.tap(find.text('Or import a photo from your gallery'));
    expect(calls, ['scan', 'import']);
  });

  testWidgets('fits 320 px at text scale 2 by scrolling, buttons in reach', (
    tester,
  ) async {
    await pumpEmpty(tester, width: 320, height: 640, textScale: 2);
    expect(tester.takeException(), isNull);
    expect(find.text('Scan a page').hitTestable(), findsOneWidget);
  });

  testWidgets('the illustrated sheet is rounded and lifted, without an edge', (
    tester,
  ) async {
    await pumpEmpty(tester);
    final sheet = decorationOf(tester, find.byType(RuledPaper));
    expect(sheet.border, isNull);
    expect(sheet.borderRadius, BorderRadius.circular(4));
    expect(sheet.boxShadow, [
      BoxShadow(
        color: AppColors.accent.withValues(alpha: 0.24),
        offset: const Offset(0, 16),
        blurRadius: 32,
      ),
    ]);
  });

  for (final height in [0.0, 40.0]) {
    testWidgets('a $height px high box is not an error', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          home: Scaffold(
            body: Column(
              children: [
                SizedBox(
                  height: height,
                  child: EmptyLibrary(onScan: () {}, onImport: () {}),
                ),
              ],
            ),
          ),
        ),
      );
      expect(tester.takeException(), isNull);
    });
  }
}
