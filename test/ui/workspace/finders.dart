import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// The page [id], in the list or the reorder grid.
Finder tile(String id) => find.byKey(ValueKey('page-$id'));

/// The add-page button.
Finder get addTile => find.byIcon(Icons.add, skipOffstage: false);

/// The scroll view of the page list.
Finder get pageScroll => find.descendant(
  of: find.byKey(const PageStorageKey('pages')),
  matching: find.byType(Scrollable),
);

/// Drags the list until the middle of page [id] shows, then taps it and waits out the double-tap timeout.
Future<void> tapPage(WidgetTester tester, String id) async {
  await tapInList(
    tester,
    find.byKey(ValueKey('page-$id'), skipOffstage: false),
  );
  await tester.pump(kDoubleTapTimeout);
}

/// Drags the list until the middle of [target], found offstage too and further down when not built, shows, then taps it.
Future<void> tapInList(WidgetTester tester, Finder target) async {
  final view = tester.getRect(pageScroll.first).deflate(8);
  for (var i = 0; i < 50; i++) {
    final shown = target.evaluate().isNotEmpty;
    final middle = shown ? tester.getCenter(target).dy : view.bottom + 300;
    if (view.contains(Offset(view.center.dx, middle))) break;
    final step = (view.center.dy - middle).clamp(-300.0, 300.0);
    await tester.drag(pageScroll.first, Offset(0, step));
    await tester.pumpAndSettle();
  }
  await tester.tap(target);
  await tester.pump();
}

/// The file the tile of page [id] shows.
String shownPath(WidgetTester tester, String id) {
  final image = tester
      .widget<Image>(
        find.descendant(of: tile(id), matching: find.byType(Image)),
      )
      .image;
  return ((image as ResizeImage).imageProvider as FileImage).file.path;
}

/// The document's style button.
Finder get styleButton => find.byKey(const ValueKey('style'));

/// Opens the style sheet with a real tap and picks [name] in it.
Future<void> pickStyle(WidgetTester tester, String name) async {
  await tester.ensureVisible(styleButton);
  await tester.tap(styleButton);
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 500));
  await tester.tap(
    find.descendant(of: find.byType(BottomSheet), matching: find.text(name)),
  );
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 500));
}
