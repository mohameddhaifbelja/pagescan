import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// The tile of page [id].
Finder tile(String id) => find.byKey(ValueKey('page-$id'));

/// The add-page tile.
Finder get addTile => find.byIcon(Icons.add);

/// The file the tile of page [id] shows.
String shownPath(WidgetTester tester, String id) {
  final image = tester
      .widget<Image>(
        find.descendant(of: tile(id), matching: find.byType(Image)),
      )
      .image;
  return ((image as ResizeImage).imageProvider as FileImage).file.path;
}
