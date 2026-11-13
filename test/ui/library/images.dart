import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;

/// Writes a blank PNG of [width] x [height] into [dir] and returns its path.
String writePng(Directory dir, int width, int height) {
  final file = File('${dir.path}/page-${width}x$height.png')
    ..writeAsBytesSync(img.encodePng(img.Image(width: width, height: height)));
  return file.path;
}

/// Pumps [widget] outside the fake clock, where file reads complete, and waits for every [Image] to load or fail.
Future<void> pumpWithImages(WidgetTester tester, Widget widget) async {
  await tester.runAsync(() async {
    await tester.pumpWidget(widget);
    for (final element in find.byType(Image).evaluate()) {
      final image = element.widget as Image;
      await precacheImage(image.image, element, onError: (_, _) {});
    }
  });
  await tester.pump();
}
