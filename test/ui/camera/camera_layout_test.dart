import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../app_font.dart';
import 'camera_screen_test.dart';

void main() {
  setUpAll(loadAppFont);

  for (final width in [320.0, 360.0, 393.0, 412.0, 430.0, 480.0]) {
    for (final height in [568.0, 960.0]) {
      for (final scale in [1.0, 1.5, 2.0]) {
        testWidgets(
          'many pages with 12 scanned shows nothing cut at ${width}x$height, text x$scale',
          (tester) async {
            tester.view
              ..physicalSize = Size(width, height)
              ..devicePixelRatio = 1;
            tester.platformDispatcher.textScaleFactorTestValue = scale;
            addTearDown(tester.view.reset);
            addTearDown(tester.platformDispatcher.clearAllTestValues);

            await Harness().pump(tester, initialPageCount: 12);
            await tester.tap(find.text('Many pages'));
            await tester.pump();

            expect(find.text('12'), findsOneWidget);
            await expectNothingCut(tester);
          },
        );
      }
    }
  }
}
