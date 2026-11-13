import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pagescan/ui/theme/tokens.dart';
import 'package:pagescan/ui/widgets/buttons.dart';

import 'host.dart';

void main() {
  testWidgets('the primary button shows its icon and label and fires', (
    tester,
  ) async {
    var taps = 0;
    await tester.pumpWidget(
      host(
        PrimaryButton(
          label: 'Scan a page',
          icon: Icons.document_scanner_outlined,
          onPressed: () => taps++,
        ),
      ),
    );

    await tester.tap(find.text('Scan a page'));

    expect(taps, 1);
    expect(find.byIcon(Icons.document_scanner_outlined), findsOneWidget);
    expect(tester.getSize(find.byType(PrimaryButton)).height, 56);
  });

  testWidgets('the primary button is accent with the glow shadow', (
    tester,
  ) async {
    await tester.pumpWidget(
      host(PrimaryButton(label: 'Share PDF', onPressed: () {})),
    );

    final decoration = decorationOf(tester, find.byType(PrimaryButton));
    expect(decoration.color, AppColors.accent);
    expect(decoration.boxShadow, AppShadows.glow);
    expect(decoration.borderRadius, AppRadius.r16);
  });

  testWidgets('the primary button fills the width it is given', (tester) async {
    await tester.pumpWidget(
      host(
        SizedBox(
          width: 300,
          child: PrimaryButton(label: 'Go', onPressed: () {}),
        ),
      ),
    );

    expect(tester.getSize(find.byType(PrimaryButton)).width, 300);
  });

  testWidgets('a disabled button ignores taps and says so', (tester) async {
    final semantics = tester.ensureSemantics();
    await tester.pumpWidget(
      host(const PrimaryButton(label: 'Share PDF', onPressed: null)),
    );

    await tester.tap(find.text('Share PDF'), warnIfMissed: false);

    expect(
      tester.getSemantics(find.text('Share PDF')),
      isSemantics(
        label: 'Share PDF',
        isButton: true,
        isEnabled: false,
        hasTapAction: false,
      ),
    );
    semantics.dispose();
  });

  testWidgets('the tint button is accent text on the accent tint', (
    tester,
  ) async {
    var taps = 0;
    await tester.pumpWidget(
      host(
        TintButton(
          label: 'Import',
          icon: Icons.image_outlined,
          onPressed: () => taps++,
        ),
      ),
    );

    await tester.tap(find.text('Import'));

    final decoration = decorationOf(tester, find.byType(TintButton));
    expect(taps, 1);
    expect(decoration.color, AppColors.accentTint);
    expect(decoration.border, Border.all(color: AppColors.accentTintBorder));
    expect(
      tester.widget<Text>(find.text('Import')).style?.color,
      AppColors.accent,
    );
    expect(tester.getSize(find.byType(TintButton)).height, 56);
  });
}
