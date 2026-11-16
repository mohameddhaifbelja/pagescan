import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// The tile of page [id].
Finder tile(String id) => find.byKey(ValueKey('page-$id'));

/// The add-page tile.
Finder get addTile => find.byIcon(Icons.add);

/// The scroll view of the page list.
Finder get pageScroll => find.descendant(
  of: find.byKey(const PageStorageKey('pages')),
  matching: find.byType(Scrollable),
);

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
  await tester.tap(styleButton);
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 500));
  await tester.tap(
    find.descendant(of: find.byType(BottomSheet), matching: find.text(name)),
  );
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 500));
}
