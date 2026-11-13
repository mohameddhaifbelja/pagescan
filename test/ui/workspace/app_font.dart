import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pagescan/ui/theme/tokens.dart';

/// Loads Plus Jakarta Sans so text measures as it will on a phone.
Future<void> loadAppFont() async {
  await (FontLoader(AppType.fontFamily)
        ..addFont(rootBundle.load('assets/fonts/PlusJakartaSans-Medium.ttf'))
        ..addFont(rootBundle.load('assets/fonts/PlusJakartaSans-Bold.ttf')))
      .load();
}

/// Expects every one of [labels] to show in full, without ellipsis or a missing line.
void expectWhole(WidgetTester tester, Iterable<String> labels) {
  for (final label in labels) {
    final paragraph = tester.renderObject<RenderParagraph>(find.text(label));
    expect(paragraph.didExceedMaxLines, isFalse, reason: label);
  }
}

/// Shows the next pumped frame [width] logical pixels wide at [textScale].
void phone(WidgetTester tester, {required double width, double textScale = 1}) {
  tester.view
    ..physicalSize = Size(width, 640)
    ..devicePixelRatio = 1;
  tester.platformDispatcher.textScaleFactorTestValue = textScale;
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
}
