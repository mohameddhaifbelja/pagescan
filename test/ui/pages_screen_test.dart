import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pagescan/core/model/corners.dart';
import 'package:pagescan/core/model/scan_filter.dart';
import 'package:pagescan/core/model/scan_page.dart';
import 'package:pagescan/session/scan_session.dart';
import 'package:pagescan/ui/pages_screen.dart';

ScanPage page(String id, ScanFilter filter) => ScanPage(
  id: id,
  sourcePath: '/tmp/$id.jpg',
  corners: Corners.inset(),
  filter: filter,
);

Future<void> pumpScreen(
  WidgetTester tester,
  ScanSession session, {
  VoidCallback? onScan,
}) => tester.pumpWidget(
  MaterialApp(
    home: PagesScreen(session: session, onScan: onScan),
  ),
);

void main() {
  testWidgets('shows the empty state when there are no pages', (tester) async {
    await pumpScreen(tester, ScanSession(), onScan: () {});

    expect(find.text('No pages yet'), findsOneWidget);
  });

  testWidgets('tapping scan calls onScan', (tester) async {
    var scans = 0;
    await pumpScreen(tester, ScanSession(), onScan: () => scans++);

    await tester.tap(find.widgetWithText(FloatingActionButton, 'Scan'));

    expect(scans, 1);
  });

  testWidgets('scan is disabled without a handler', (tester) async {
    await pumpScreen(tester, ScanSession());

    final button = tester.widget<FloatingActionButton>(
      find.byType(FloatingActionButton),
    );
    expect(button.onPressed, isNull);
  });

  testWidgets('lists pages in order and follows session changes', (
    tester,
  ) async {
    final session = ScanSession()..add(page('a', ScanFilter.color));
    await pumpScreen(tester, session, onScan: () {});

    expect(find.text('No pages yet'), findsNothing);
    expect(find.text('Page 1'), findsOneWidget);

    session.add(page('b', ScanFilter.blackWhite));
    await tester.pump();

    expect(find.text('Page 2'), findsOneWidget);
    expect(find.text('Black & white'), findsOneWidget);

    session.clear();
    await tester.pump();

    expect(find.text('No pages yet'), findsOneWidget);
  });
}
