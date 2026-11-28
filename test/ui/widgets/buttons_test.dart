import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pagescan/ui/theme/tokens.dart';
import 'package:pagescan/ui/widgets/buttons.dart';

import '../app_font.dart';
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
    final dim = find.descendant(
      of: find.byType(PrimaryButton),
      matching: find.byType(Opacity),
    );
    expect(tester.widget<Opacity>(dim).opacity, 0.64);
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

  testWidgets('a trailing icon follows the label', (tester) async {
    await tester.pumpWidget(
      host(
        PrimaryButton(
          label: 'Review and export',
          trailingIcon: Icons.arrow_forward,
          onPressed: () {},
        ),
      ),
    );

    final label = tester.getCenter(find.text('Review and export'));
    final arrow = tester.getCenter(find.byIcon(Icons.arrow_forward));
    expect(arrow.dx, greaterThan(label.dx));
  });

  testWidgets('side padding is 24 on the tint button and 16 on the primary', (
    tester,
  ) async {
    phone(tester, width: 393);
    await tester.pumpWidget(
      host(
        Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TintButton(label: 'Save', icon: Icons.save, onPressed: () {}),
            PrimaryButton(label: 'Go', icon: Icons.check, onPressed: () {}),
          ],
        ),
      ),
    );

    double inset(Type button, IconData icon) =>
        tester.getTopLeft(find.byIcon(icon)).dx -
        tester.getTopLeft(find.byType(button)).dx;
    expect(inset(TintButton, Icons.save), 24);
    expect(inset(PrimaryButton, Icons.check), 16);
  });

  group('with the real font', () {
    setUpAll(loadAppFont);

    final buttons = [
      PrimaryButton(
        label: 'Scan a page',
        icon: Icons.document_scanner_outlined,
        onPressed: () {},
      ),
      PrimaryButton(label: 'Flatten page', icon: Icons.check, onPressed: () {}),
      PrimaryButton(label: 'Scan something else', onPressed: () {}),
      PrimaryButton(
        label: 'Share images',
        icon: Icons.share_outlined,
        onPressed: () {},
      ),
      PrimaryButton(
        label: 'Review and export',
        trailingIcon: Icons.arrow_forward,
        onPressed: () {},
      ),
      TintButton(label: 'Save', icon: Icons.download_rounded, onPressed: () {}),
      TintButton(label: 'Try again', icon: Icons.refresh, onPressed: () {}),
    ];

    for (final width in phoneWidths) {
      for (final scale in textScales) {
        testWidgets(
          'at $width px, text scale $scale, no full-width label is cut',
          (tester) async {
            phone(tester, width: width, textScale: scale);
            await tester.pumpWidget(
              host(
                SingleChildScrollView(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: buttons,
                  ),
                ),
              ),
            );

            await expectNothingCut(tester);
            for (final button in buttons) {
              expect(
                tester.getSize(find.byWidget(button)).height,
                greaterThanOrEqualTo(56),
              );
            }
          },
        );
      }
    }
  });
}
