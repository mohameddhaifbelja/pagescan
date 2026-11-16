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
        'on a ${phone.name} at text scale $scale a tapped page shows its tools in full beside it',
        (tester) async {
          await loadAppFont();
          await h.pump(tester, ['a', 'b', 'c']);
          realPhone(tester, phone.screen, scale, phone.bars);
          await tester.pumpAndSettle();
          expectTextWhole(tester);

          await tapPage(tester, 'b');
          await tester.pumpAndSettle();

          expect(tester.takeException(), isNull);
          final tools = find.byType(PageTools);
          final buttons = find.descendant(
            of: tools,
            matching: find.byType(TapSurface),
          );
          expectInView(tester, tools);
          expect(buttons, findsNWidgets(6));
          for (var i = 0; i < 6; i++) {
            final size = tester.getSize(buttons.at(i));
            expect(size.shortestSide, greaterThanOrEqualTo(48));
          }
          final page = tester.getRect(tile('b'));
          expect(page.overlaps(tester.getRect(pageScroll.first)), isTrue);

          await tester.tap(find.text('Turn right'));
          await tester.pumpAndSettle();
          expect((await h.stored()).pages[1].quarterTurns, 1);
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
          await tapPage(tester, 'b');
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

  testWidgets(
    'on a 412 x 915 phone a real tap on Corners works while the undo message shows',
    (tester) async {
      await loadAppFont();
      await h.pump(tester, ['a', 'b', 'c']);
      realPhone(tester, const Size(412, 915), 1, _systemBars.first);
      await tester.pumpAndSettle();
      await tapPage(tester, 'a');
      await tester.tap(find.text('Delete'));
      await tester.pumpAndSettle();
      await tapPage(tester, 'b');
      await tester.pumpAndSettle();

      await tester.tap(find.text('Corners'));
      await tester.pumpAndSettle();

      expect(h.calls, ['corners b']);
      await outlastUndo(tester);
    },
  );

  for (final (screen, scale) in [
    (const Size(412, 915), 1.0),
    (const Size(360, 640), 1.0),
    (const Size(360, 640), 2.0),
  ]) {
    testWidgets(
      'on a ${screen.width.toInt()} x ${screen.height.toInt()} phone at text scale $scale Add page takes a real tap at the end of the list while the undo message shows',
      (tester) async {
        await loadAppFont();
        await h.pump(tester, ['a', 'b', 'c', 'd']);
        realPhone(tester, screen, scale, _systemBars.first);
        await tester.pumpAndSettle();
        await tapPage(tester, 'a');
        await tester.tap(find.text('Delete'));
        await tester.pumpAndSettle();

        await tester.drag(pageScroll.first, const Offset(0, -6000));
        await tester.pump(const Duration(milliseconds: 600));
        final add = find.widgetWithText(TintButton, 'Add page');
        final message = tester.getRect(find.byType(SnackBar));
        expect(
          tester.getRect(add).bottom,
          lessThanOrEqualTo(message.top + 0.5),
        );
        await tester.tap(add);
        await tester.pumpAndSettle();

        expect(h.calls, ['add 2']);
        await outlastUndo(tester);
      },
    );
  }

  for (final screen in [const Size(360, 640), const Size(412, 915)]) {
    for (final bars in _systemBars) {
      final name =
          '${screen.width.toInt()} x ${screen.height.toInt()} phone at text scale 2.0 with ${bars.top.toInt()}/${bars.bottom.toInt()} bars';
      testWidgets('on a $name the style is picked with no page selected', (
        tester,
      ) async {
        await loadAppFont();
        await h.pump(tester, ['a', 'b', 'c']);
        realPhone(tester, screen, 2, bars);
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
      });

      testWidgets(
        'on a $name the last page, its tools, Reorder and Add page take real taps',
        (tester) async {
          await loadAppFont();
          await h.pump(tester, ['a', 'b', 'c']);
          realPhone(tester, screen, 2, bars);
          await tester.pumpAndSettle();

          expectInView(tester, find.text('Reorder'));
          await tester.tap(find.text('Reorder'));
          await tester.pumpAndSettle();
          expectInView(tester, find.text('Done'));
          await tester.tap(find.text('Done'));
          await tester.pumpAndSettle();

          await tapPage(tester, 'c');
          await tester.pumpAndSettle();
          await tester.tap(find.text('Turn left'));
          await tester.pumpAndSettle();
          expect((await h.stored()).pages[2].quarterTurns, 3);
          await tester.tap(find.text('Add after'));
          await tester.pumpAndSettle();

          await tapInList(tester, addTile);
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
          expect(h.calls, ['add 2', 'add 2']);
        },
      );
    }
  }

  testWidgets(
    'on a 393 x 844 phone at text scale 1.0 Reorder and the tools sit just above the bottom bar',
    (tester) async {
      await loadAppFont();
      await h.pump(tester, ['a', 'b', 'c']);
      realPhone(tester, const Size(393, 844), 1, _systemBars.first);
      await tester.pumpAndSettle();

      for (final select in [false, true]) {
        if (select) await tapPage(tester, 'a');
        await tester.pumpAndSettle();
        final bar = find.widgetWithText(PrimaryButton, 'Review and export');
        final strip = select
            ? find.byType(PageTools)
            : find.widgetWithText(TintButton, 'Reorder');
        expect(
          tester.getRect(bar).top - tester.getRect(strip).bottom,
          inInclusiveRange(16, 32),
        );
      }
    },
  );
}
