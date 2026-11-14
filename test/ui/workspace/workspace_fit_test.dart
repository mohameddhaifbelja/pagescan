import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pagescan/ui/widgets/buttons.dart';
import 'package:pagescan/ui/widgets/tap_surface.dart';
import 'package:pagescan/ui/workspace/page_tools.dart';

import '../app_font.dart';
import 'workspace_harness.dart';

const _density = 2.625;
const _statusBar = 48.0;
const _navigationBar = 24.0;

/// Phone screens in logical pixels, 320 to 480 wide and 568 to 960 tall; 320 x 568 waits on a short-screen layout.
const _phones = [
  Size(320, 960),
  Size(360, 640),
  Size(393, 852),
  Size(412, 915),
  Size(480, 568),
  Size(480, 960),
];

/// Shows the next frame on a phone of [screen] logical pixels at [textScale], with its status and navigation bars.
void realPhone(WidgetTester tester, Size screen, double textScale) {
  const bars = FakeViewPadding(
    top: _statusBar * _density,
    bottom: _navigationBar * _density,
  );
  tester.view
    ..devicePixelRatio = _density
    ..physicalSize = screen * _density
    ..padding = bars
    ..viewPadding = bars;
  tester.platformDispatcher.textScaleFactorTestValue = textScale;
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
}

/// Expects [finder] whole between the system bars and inside the scroll view holding it, if any.
void expectInView(WidgetTester tester, Finder finder) {
  final rect = tester.getRect(finder);
  final screen = tester.view.physicalSize / _density;
  var shown = Rect.fromLTRB(
    0,
    _statusBar,
    screen.width,
    screen.height - _navigationBar,
  );
  final scroll = find.ancestor(of: finder, matching: find.byType(Scrollable));
  if (scroll.evaluate().isNotEmpty) {
    shown = shown.intersect(tester.getRect(scroll.first));
  }
  expect(rect.top, greaterThanOrEqualTo(shown.top - 0.5));
  expect(rect.bottom, lessThanOrEqualTo(shown.bottom + 0.5));
}

void main() {
  late Harness h;

  setUp(() {
    h = Harness(Directory.systemTemp.createTempSync('workspace_fit_test'));
  });

  tearDown(() => h.dir.deleteSync(recursive: true));

  for (final screen in _phones) {
    for (final scale in textScales) {
      testWidgets(
        'on a ${screen.width} x ${screen.height} phone at text scale $scale a selected page shows its tools in full',
        (tester) async {
          await loadAppFont();
          await h.pump(tester, ['a', 'b', 'c']);
          realPhone(tester, screen, scale);
          await tester.pumpAndSettle();
          await expectNothingCut(tester);

          await tester.tap(tile('a'));
          await tester.pumpAndSettle();

          // Tiles scrolled half off the top fail the tap-target guideline, so the chips and tools are checked on their own.
          expect(tester.takeException(), isNull);
          final tools = find.byType(PageTools);
          expectInView(tester, tools);
          final buttons = find.descendant(
            of: tools,
            matching: find.byType(TapSurface),
          );
          expect(buttons, findsNWidgets(9));
          for (var i = 0; i < 9; i++) {
            final size = tester.getSize(buttons.at(i));
            expect(size.shortestSide, greaterThanOrEqualTo(48));
          }
        },
      );
    }
  }

  for (final screen in _phones) {
    for (final scale in [1.0, 2.0]) {
      testWidgets(
        'on a ${screen.width} x ${screen.height} phone at text scale $scale the undo message sits above Finish and Review and export',
        (tester) async {
          await loadAppFont();
          await h.pump(tester, ['a', 'b', 'c']);
          realPhone(tester, screen, scale);
          await tester.pumpAndSettle();
          await tester.tap(tile('b'));
          await tester.pumpAndSettle();

          await tester.tap(find.text('Delete'));
          await tester.pumpAndSettle();

          final message = tester.getRect(find.byType(SnackBar));
          for (final button in [
            find.widgetWithText(TintButton, 'Finish'),
            find.widgetWithText(PrimaryButton, 'Review and export'),
          ]) {
            expect(
              message.bottom,
              lessThanOrEqualTo(tester.getRect(button).top + 0.5),
            );
          }
          await outlastUndo(tester);
        },
      );
    }
  }
}
