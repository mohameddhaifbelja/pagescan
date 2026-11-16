import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pagescan/core/model/scan_filter.dart';
import 'package:pagescan/ui/widgets/buttons.dart';
import 'package:pagescan/ui/widgets/tap_surface.dart';
import 'package:pagescan/ui/workspace/page_tools.dart';

import '../app_font.dart';
import 'workspace_harness.dart';

const _density = 2.625;

/// Phone widths and heights in logical pixels; every pair is a screen.
const _widths = [320.0, 360.0, 393.0, 412.0, 430.0, 480.0];
const _heights = [568.0, 640.0, 780.0, 960.0];

/// Status and navigation bar heights: a plain status bar or a camera cutout, over three-button navigation.
const _systemBars = [(top: 24.0, bottom: 48.0), (top: 48.0, bottom: 48.0)];

typedef SystemBars = ({double top, double bottom});

/// Every screen with every pair of system bars, named for a test title.
final _phones = [
  for (final width in _widths)
    for (final height in _heights)
      for (final bars in _systemBars)
        (
          name:
              '${width.toInt()} x ${height.toInt()} phone with ${bars.top.toInt()}/${bars.bottom.toInt()} bars',
          screen: Size(width, height),
          bars: bars,
        ),
];

/// Shows the next frame on a phone of [screen] logical pixels at [textScale], with its status and navigation [bars].
void realPhone(
  WidgetTester tester,
  Size screen,
  double textScale,
  SystemBars bars,
) {
  final padding = FakeViewPadding(
    top: bars.top * _density,
    bottom: bars.bottom * _density,
  );
  tester.view
    ..devicePixelRatio = _density
    ..physicalSize = screen * _density
    ..padding = padding
    ..viewPadding = padding;
  tester.platformDispatcher.textScaleFactorTestValue = textScale;
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
}

/// Expects [finder] whole between the system bars and inside the scroll view holding it, if any.
void expectInView(WidgetTester tester, Finder finder) {
  final rect = tester.getRect(finder);
  final screen = tester.view.physicalSize / _density;
  final bars = tester.view.padding;
  var shown = Rect.fromLTRB(
    0,
    bars.top / _density,
    screen.width,
    screen.height - bars.bottom / _density,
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

  for (final phone in _phones) {
    for (final scale in textScales) {
      testWidgets(
        'on a ${phone.name} at text scale $scale a selected page shows its tools in full',
        (tester) async {
          await loadAppFont();
          await h.pump(tester, ['a', 'b', 'c']);
          realPhone(tester, phone.screen, scale, phone.bars);
          await tester.pumpAndSettle();
          await expectNothingCut(tester);

          await tester.ensureVisible(tile('a'));
          await tester.tap(tile('a'));
          await tester.pumpAndSettle();

          // Tiles scrolled half off the top fail the tap-target guideline, so the tools are checked on their own.
          expect(tester.takeException(), isNull);
          final tools = find.byType(PageTools);
          final buttons = find.descendant(
            of: tools,
            matching: find.byType(TapSurface),
          );
          expectInView(tester, tools);
          expect(buttons, findsNWidgets(5));
          for (var i = 0; i < 5; i++) {
            final size = tester.getSize(buttons.at(i));
            expect(size.shortestSide, greaterThanOrEqualTo(48));
          }

          await tester.ensureVisible(tile('a'));
          await tester.pumpAndSettle();
          expectInView(tester, tile('a'));
        },
      );
    }
  }

  for (final phone in _phones) {
    for (final scale in [1.0, 2.0]) {
      testWidgets(
        'on a ${phone.name} at text scale $scale the undo message sits above Review and export',
        (tester) async {
          await loadAppFont();
          await h.pump(tester, ['a', 'b', 'c']);
          realPhone(tester, phone.screen, scale, phone.bars);
          await tester.pumpAndSettle();
          await tester.ensureVisible(tile('b'));
          await tester.tap(tile('b'));
          await tester.pumpAndSettle();

          await tester.tap(find.text('Delete'));
          await tester.pumpAndSettle();

          final message = tester.getRect(find.byType(SnackBar));
          final button = find.widgetWithText(
            PrimaryButton,
            'Review and export',
          );
          expect(
            message.bottom,
            lessThanOrEqualTo(tester.getRect(button).top + 0.5),
          );
          await outlastUndo(tester);
        },
      );
    }
  }

  for (final bars in _systemBars) {
    testWidgets(
      'on a 720 x 1280 px screen (360 x 640) at text scale 2.0 with ${bars.top.toInt()}/${bars.bottom.toInt()} bars the style is picked with no page selected',
      (tester) async {
        await loadAppFont();
        await h.pump(tester, ['a', 'b', 'c']);
        realPhone(tester, const Size(360, 640), 2, bars);
        await tester.pumpAndSettle();

        expectInView(tester, styleButton);
        expect(tester.getSize(styleButton).height, greaterThanOrEqualTo(48));
        await tester.tap(styleButton);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        final bw = find.descendant(
          of: find.byType(BottomSheet),
          matching: find.text('B&W'),
        );
        expectInView(tester, bw);
        await tester.tap(bw);
        await tester.pumpAndSettle();

        expect(find.text('Style: B&W'), findsOneWidget);
        expect((await h.stored()).pages.map((p) => p.filter).toSet(), {
          ScanFilter.blackWhite,
        });
      },
    );
  }

  testWidgets(
    'on a 393 x 844 phone at text scale 1.0 the tools stay pinned over the bottom bar and nothing scrolls',
    (tester) async {
      await loadAppFont();
      await h.pump(tester, ['a', 'b', 'c']);
      realPhone(tester, const Size(393, 844), 1, _systemBars.first);
      await tester.pumpAndSettle();

      for (final select in [false, true]) {
        if (select) await tester.tap(tile('a'));
        await tester.pumpAndSettle();
        final scrolls = find.byType(Scrollable);
        for (final body in tester.stateList<ScrollableState>(scrolls)) {
          expect(body.position.maxScrollExtent, 0);
        }
        final bar = find.widgetWithText(PrimaryButton, 'Review and export');
        final tools = select
            ? find.byType(PageTools)
            : find.textContaining('Tap a page');
        expect(
          tester.getRect(bar).top - tester.getRect(tools).bottom,
          inInclusiveRange(16, 32),
        );
      }
    },
  );
}
