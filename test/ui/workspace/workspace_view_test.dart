import 'dart:io';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_test/flutter_test.dart';

import 'checking_store.dart';
import 'fakes.dart';
import 'workspace_harness.dart';

/// How far the page list is scrolled.
double offset(WidgetTester tester) =>
    tester.state<ScrollableState>(pageScroll.first).position.pixels;

/// Whether all of page [id] is inside the page list's view.
bool inView(WidgetTester tester, String id) {
  final view = tester.getRect(pageScroll.first).inflate(1);
  final page = tester.getRect(tile(id));
  return view.contains(page.topLeft) && view.contains(page.bottomRight);
}

/// Double-taps page [id] with two real taps.
Future<void> doubleTap(WidgetTester tester, String id) async {
  await tester.tap(tile(id));
  await tester.pump(kDoubleTapMinTime);
  await tester.tap(tile(id));
  await tester.pumpAndSettle();
}

void main() {
  late Harness h;

  setUp(() => h = Harness(Directory.systemTemp.createTempSync('view_test')));
  tearDown(() => h.dir.deleteSync(recursive: true));

  for (final (way, close) in <(String, Future<void> Function(WidgetTester))>[
    ('Close', (t) => t.tap(find.byIcon(Icons.close))),
    ('system back', (t) => t.binding.handlePopRoute()),
  ]) {
    testWidgets('a double tap zooms the page; $way returns to the same place', (
      tester,
    ) async {
      await h.pump(tester, ['a', 'b', 'c', 'd', 'e']);
      await tester.drag(pageScroll.first, const Offset(0, -700));
      await tester.pumpAndSettle();
      final before = offset(tester);
      expect(before, greaterThan(0));

      await doubleTap(tester, 'c');
      final zoom = tester.widget<InteractiveViewer>(
        find.byType(InteractiveViewer),
      );
      expect((zoom.minScale, zoom.maxScale), (1, 5));

      await close(tester);
      await tester.pumpAndSettle();
      expect(find.byType(InteractiveViewer), findsNothing);
      expect(offset(tester), before);
      expect(h.calls, isEmpty);
    });
  }

  testWidgets('a screen reader can zoom a page with its Zoom action', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    await h.pump(tester, ['a', 'b']);
    final id = CustomSemanticsAction.getIdentifier(
      const CustomSemanticsAction(label: 'Zoom'),
    );

    tester.semantics.performAction(
      find.semantics.byLabel('Page 2 of 2'),
      SemanticsAction.customAction,
      args: id,
    );
    await tester.pumpAndSettle();

    expect(find.byType(InteractiveViewer), findsOneWidget);
    semantics.dispose();
  });

  testWidgets('a single tap selects only once a double tap is ruled out', (
    tester,
  ) async {
    await h.pump(tester, ['a', 'b']);
    await tester.tap(tile('b'));
    await tester.pump();
    expect(find.text('Turn left'), findsNothing);

    await tester.pump(kDoubleTapTimeout);
    expect(find.text('Turn left'), findsOneWidget);
  });

  testWidgets('a page added under another screen shows once it closes', (
    tester,
  ) async {
    await h.pump(tester, ['a', 'b', 'c', 'd', 'e']);
    final navigator = tester.state<NavigatorState>(find.byType(Navigator));
    navigator.push(MaterialPageRoute<void>(builder: (_) => const Scaffold()));
    await tester.pumpAndSettle();

    await writeBehind(
      h.store,
      h.doc.id,
      (d) => d.insertPageAfter(4, realPage(h.dir, 'cam')),
    );
    await tester.pumpAndSettle();

    navigator.pop();
    await tester.pumpAndSettle();
    expect(inView(tester, 'cam'), isTrue);
  });

  testWidgets('a retaken page shows; a turn keeps the list where it was', (
    tester,
  ) async {
    await h.pump(tester, ['a', 'b', 'c', 'd', 'e']);
    await tapPage(tester, 'd');
    final before = offset(tester);
    await tester.tap(find.text('Turn right'));
    await tester.pumpAndSettle();
    expect(offset(tester), before);

    await tester.drag(pageScroll.first, const Offset(0, 3000));
    await tester.pumpAndSettle();
    await writeBehind(
      h.store,
      h.doc.id,
      (d) => d.replacePage(realPage(h.dir, 'd').copyWith(flatPath: fresh(h))),
    );
    await tester.pumpAndSettle();
    expect(inView(tester, 'd'), isTrue);
  });
}

/// A new flat file, as a retake or redone corners write.
String fresh(Harness h) {
  final path = '${h.dir.path}/flat/d-again.jpg';
  writePng(path);
  return path;
}
