import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pagescan/ui/theme/tokens.dart';
import 'package:pagescan/ui/widgets/square_icon_button.dart';

import 'host.dart';

void main() {
  testWidgets('the icon button is a 48 square reached by its label', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    var taps = 0;
    await tester.pumpWidget(
      host(
        SquareIconButton(
          icon: Icons.arrow_back,
          semanticLabel: 'Back to library',
          onPressed: () => taps++,
        ),
      ),
    );

    await tester.tap(find.bySemanticsLabel('Back to library'));

    expect(taps, 1);
    expect(tester.getSize(find.byType(SquareIconButton)), const Size(48, 48));
    expect(
      tester.getSemantics(find.byIcon(Icons.arrow_back)),
      isSemantics(label: 'Back to library', isButton: true),
    );
    semantics.dispose();
  });

  testWidgets('the tone picks the light or on-dark colours', (tester) async {
    Future<(Color?, Color?)> colours(AppTone tone) async {
      await tester.pumpWidget(
        host(
          SquareIconButton(
            icon: Icons.close,
            semanticLabel: 'Close camera',
            tone: tone,
            onPressed: () {},
          ),
        ),
      );
      final fill = decorationOf(tester, find.byType(SquareIconButton)).color;
      return (fill, tester.widget<Icon>(find.byIcon(Icons.close)).color);
    }

    expect(await colours(AppTone.light), (AppColors.inkTint, AppColors.ink));
    expect(await colours(AppTone.dark), (
      AppColors.onDarkSurface,
      AppColors.onDark,
    ));
  });
}
