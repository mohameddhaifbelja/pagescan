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

/// Shows the next frame as a 20:9 phone [width] logical pixels wide at [textScale], with its status and navigation bars.
void realPhone(WidgetTester tester, double width, double textScale) {
  const bars = FakeViewPadding(
    top: _statusBar * _density,
    bottom: _navigationBar * _density,
  );
  tester.view
    ..devicePixelRatio = _density
    ..physicalSize = Size(width * _density, width * 20 / 9 * _density)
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

  for (final width in phoneWidths) {
    for (final scale in textScales) {
      testWidgets(
        'on a $width px phone at text scale $scale a selected page shows its tools in full',
        (tester) async {
          await loadAppFont();
          await h.pump(tester, ['a', 'b', 'c']);
          realPhone(tester, width, scale);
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

  for (final scale in [1.0, 2.0]) {
    testWidgets(
      'at text scale $scale the undo message sits above Finish and Review and export',
      (tester) async {
        await loadAppFont();
        await h.pump(tester, ['a', 'b', 'c']);
        realPhone(tester, 393, scale);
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
