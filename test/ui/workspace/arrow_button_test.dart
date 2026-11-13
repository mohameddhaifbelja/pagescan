import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pagescan/ui/theme/tokens.dart';
import 'package:pagescan/ui/workspace/arrow_button.dart';

import '../widgets/host.dart';

void main() {
  testWidgets('shows the label before a trailing arrow and taps through', (
    tester,
  ) async {
    var taps = 0;
    await tester.pumpWidget(
      host(ArrowButton(label: 'Review and export', onPressed: () => taps++)),
    );

    final label = tester.getCenter(find.text('Review and export'));
    final arrow = tester.getCenter(find.byIcon(Icons.arrow_forward));
    expect(arrow.dx, greaterThan(label.dx));
    expect(tester.getSize(find.byType(ArrowButton)).height, 56);
    expect(
      decorationOf(tester, find.byType(ArrowButton)).color,
      AppColors.accent,
    );

    await tester.tap(find.byType(ArrowButton));
    expect(taps, 1);
  });

  testWidgets('dims when disabled', (tester) async {
    await tester.pumpWidget(
      host(const ArrowButton(label: 'Review and export', onPressed: null)),
    );

    final opacity = tester.widget<Opacity>(
      find.descendant(
        of: find.byType(ArrowButton),
        matching: find.byType(Opacity),
      ),
    );
    expect(opacity.opacity, lessThan(1));
  });
}
