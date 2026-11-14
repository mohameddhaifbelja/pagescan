import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pagescan/ui/theme/tokens.dart';
import 'package:pagescan/ui/widgets/status_pill.dart';

import '../app_font.dart';
import 'host.dart';

void main() {
  testWidgets('the pill is accent caption text on the accent tint', (
    tester,
  ) async {
    await tester.pumpWidget(host(const StatusPill(label: 'Draft')));

    final text = tester.widget<Text>(find.text('Draft'));
    expect(text.style?.color, AppColors.accent);
    expect(text.style?.fontSize, 12);
    expect(
      decorationOf(tester, find.byType(StatusPill)).color,
      AppColors.accentTint,
    );
    expect(tester.getSize(find.byType(StatusPill)).height, 32);
  });

  group('with the real font', () {
    setUpAll(loadAppFont);

    for (final width in phoneWidths) {
      for (final scale in textScales) {
        testWidgets(
          'at $width px, text scale $scale, the label reads in full',
          (tester) async {
            phone(tester, width: width, textScale: scale);
            await tester.pumpWidget(
              host(
                const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    StatusPill(label: 'Draft'),
                    StatusPill(label: 'Finished'),
                  ],
                ),
              ),
            );

            await expectNothingCut(tester);
          },
        );
      }
    }
  });
}
