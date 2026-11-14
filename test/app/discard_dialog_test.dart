import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pagescan/app/discard_dialog.dart';
import 'package:pagescan/ui/theme/app_theme.dart';

import '../ui/app_font.dart';

void main() {
  setUpAll(loadAppFont);

  for (final photos in [1, 2]) {
    for (final width in phoneWidths) {
      for (final scale in textScales) {
        testWidgets('$photos photo(s) at $width wide, text x$scale', (
          tester,
        ) async {
          const ratio = 2.625;
          final height = width < 350 ? 568.0 : 780.0;
          tester.view
            ..physicalSize = Size(width * ratio, height * ratio)
            ..devicePixelRatio = ratio;
          tester.platformDispatcher.textScaleFactorTestValue = scale;
          addTearDown(tester.view.reset);
          addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
          await tester.pumpWidget(
            MaterialApp(
              theme: AppTheme.light,
              home: Builder(
                builder: (context) => Scaffold(
                  body: Center(
                    child: TextButton(
                      style: TextButton.styleFrom(
                        minimumSize: const Size(48, 48),
                      ),
                      onPressed: () => confirmDiscard(context, photos),
                      child: const Text('Go'),
                    ),
                  ),
                ),
              ),
            ),
          );
          await tester.tap(find.text('Go'));
          await tester.pumpAndSettle();

          await expectNothingCut(tester, within: find.byType(AlertDialog));
        });
      }
    }
  }
}
