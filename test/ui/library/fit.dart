import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pagescan/testing/fakes.dart';
import 'package:pagescan/ui/widgets/tap_surface.dart';

import '../app_font.dart';
import 'library_host.dart';

/// A phone screen: its size in logical pixels, status and navigation bar heights, and text scale.
typedef Phone = ({
  double width,
  double height,
  double top,
  double bottom,
  double scale,
});

/// Shows the library for [store] on [phone] in the real font; [settle] lets the first load finish.
Future<void> pumpOnPhone(
  WidgetTester tester,
  Phone phone,
  InMemoryDocumentStore store, {
  bool settle = true,
}) async {
  await tester.runAsync(loadAppFont);
  final bars = FakeViewPadding(top: phone.top, bottom: phone.bottom);
  tester.view
    ..devicePixelRatio = 1
    ..padding = bars
    ..viewPadding = bars;
  await pumpLibrary(
    tester,
    store,
    width: phone.width,
    height: phone.height,
    textScale: phone.scale,
    settle: settle,
  );
  if (settle) await tester.pumpAndSettle();
}

/// Raises a 300 px keyboard on [phone], covering its navigation bar.
Future<void> raiseKeyboard(WidgetTester tester, Phone phone) async {
  tester.view
    ..viewInsets = const FakeViewPadding(bottom: 300)
    ..padding = FakeViewPadding(top: phone.top);
  await tester.pumpAndSettle();
}

final _controls = find.byWidgetPredicate(
  (w) => w is TapSurface || w is TextButton || w is ListTile || w is TextField,
);

/// The scrolling results of the library screen.
final resultsList = find.descendant(
  of: find.byType(CustomScrollView),
  matching: find.byType(Scrollable),
);

Rect _rect(RenderObject o) {
  final box = o as RenderBox;
  return box.localToGlobal(Offset.zero) & box.size;
}

/// Expects no overflow, a layout that holds still, no text cut but [names], and every control [within] (default: the screen) 48 px or more and reachable.
Future<void> expectFits(
  WidgetTester tester,
  Phone phone, {
  Finder? within,
  Set<String> names = const {},
}) async {
  Finder scoped(Finder f) =>
      within == null ? f : find.descendant(of: within, matching: f);
  List<Rect> rects() => [
    for (final f in [find.byType(RichText), scoped(_controls)])
      ...tester.renderObjectList(f).map(_rect),
  ];
  final before = rects();
  await tester.pump();
  await tester.pump();
  expect(rects(), before, reason: 'the layout moved between frames');
  await expectNothingCut(
    tester,
    within: scoped(
      find.byWidgetPredicate(
        (w) => w is Icon || w is Text && !names.any((w.data ?? '').contains),
      ),
    ),
  );
  final screen = Rect.fromLTRB(
    0,
    phone.top,
    phone.width,
    phone.height - math.max(phone.bottom, tester.view.viewInsets.bottom),
  );
  await _expectReachable(tester, scoped(_controls), screen);
  if (within == null && resultsList.evaluate().isNotEmpty) {
    final position = tester.state<ScrollableState>(resultsList.first).position;
    for (var i = 0; i < 3; i++) {
      position.jumpTo(position.maxScrollExtent);
      await tester.pump();
    }
    await _expectReachable(tester, _controls, screen);
  }
  expect(tester.takeException(), isNull);
}

/// Expects each of [controls] 48 px or more, and tappable in view on [screen] once scrolled to; one taller than its scroll area fills it.
Future<void> _expectReachable(
  WidgetTester tester,
  Finder controls,
  Rect screen,
) async {
  for (final control in controls.evaluate().toList()) {
    if (!control.mounted) continue;
    final what =
        '${control.widget.runtimeType} at ${_rect(control.renderObject!)}';
    final scrollable = Scrollable.maybeOf(control);
    var port = screen;
    if (scrollable != null) {
      await Scrollable.ensureVisible(control);
      await tester.pump();
      port = screen.intersect(_rect(scrollable.context.findRenderObject()!));
    }
    final rect = _rect(control.renderObject!);
    expect(rect.shortestSide, greaterThanOrEqualTo(48), reason: what);
    expect(
      rect.intersect(port).height,
      closeTo(math.min(rect.height, port.height), 0.5),
      reason: '$what is not in view of $port',
    );
    expect(rect.left, greaterThanOrEqualTo(port.left - 0.5), reason: what);
    expect(rect.right, lessThanOrEqualTo(port.right + 0.5), reason: what);
    expect(
      find.byElementPredicate((e) => identical(e, control)).hitTestable(),
      findsOneWidget,
      reason: '$what cannot be tapped',
    );
  }
}
