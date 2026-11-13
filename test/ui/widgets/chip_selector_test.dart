import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pagescan/ui/theme/tokens.dart';
import 'package:pagescan/ui/widgets/chip_selector.dart';

import '../app_font.dart';
import 'host.dart';

enum _Size { auto, a4, letter }

Widget _selector({
  required _Size selected,
  AppTone tone = AppTone.light,
  ValueChanged<_Size>? onSelected,
}) {
  return host(
    SizedBox(
      width: 358,
      child: ChipSelector<_Size>(
        options: _Size.values,
        selected: selected,
        labelOf: (s) => switch (s) {
          _Size.auto => 'Auto',
          _Size.a4 => 'A4',
          _Size.letter => 'Letter',
        },
        tone: tone,
        onSelected: onSelected ?? (_) {},
      ),
    ),
  );
}

Color? _fill(WidgetTester tester, String label) {
  final chip = find.ancestor(
    of: find.text(label),
    matching: find.byType(DecoratedBox),
  );
  return (tester.widget<DecoratedBox>(chip.first).decoration as BoxDecoration)
      .color;
}

void main() {
  testWidgets('tapping a chip selects its option', (tester) async {
    final picked = <_Size>[];
    await tester.pumpWidget(
      _selector(selected: _Size.auto, onSelected: picked.add),
    );

    await tester.tap(find.text('A4'));

    expect(picked, [_Size.a4]);
  });

  testWidgets('chips share the width and are at least 48 high', (tester) async {
    await tester.pumpWidget(_selector(selected: _Size.auto));

    final sizes = [
      for (final label in ['Auto', 'A4', 'Letter'])
        tester.getSize(
          find.ancestor(of: find.text(label), matching: find.byType(InkWell)),
        ),
    ];
    expect(sizes.map((s) => s.width).toSet().length, 1);
    expect(sizes.every((s) => s.height >= 48), isTrue);
  });

  testWidgets('chips sit 8 px apart on a 393 px phone', (tester) async {
    phone(tester, width: 393);
    await tester.pumpWidget(_selector(selected: _Size.auto));

    Rect chip(String label) => tester.getRect(
      find.ancestor(of: find.text(label), matching: find.byType(InkWell)),
    );
    expect(chip('A4').left - chip('Auto').right, 8);
    expect(chip('Letter').left - chip('A4').right, 8);
  });

  testWidgets('the selected chip is announced as selected', (tester) async {
    final semantics = tester.ensureSemantics();
    await tester.pumpWidget(_selector(selected: _Size.letter));

    expect(
      tester.getSemantics(find.text('Letter')),
      isSemantics(label: 'Letter', isButton: true, isSelected: true),
    );
    expect(
      tester.getSemantics(find.text('A4')),
      isSemantics(label: 'A4', isButton: true, isSelected: false),
    );
    semantics.dispose();
  });

  testWidgets('light chips are ink on tint, selected chips invert', (
    tester,
  ) async {
    await tester.pumpWidget(_selector(selected: _Size.auto));

    expect(_fill(tester, 'Auto'), AppColors.ink);
    expect(_fill(tester, 'A4'), AppColors.inkTint);
    expect(
      tester.widget<Text>(find.text('Auto')).style?.color,
      AppColors.surface,
    );
  });

  testWidgets('dark chips are white when selected, on-dark otherwise', (
    tester,
  ) async {
    await tester.pumpWidget(
      _selector(selected: _Size.auto, tone: AppTone.dark),
    );

    expect(_fill(tester, 'Auto'), AppColors.onDark);
    expect(tester.widget<Text>(find.text('Auto')).style?.color, AppColors.ink);
    expect(_fill(tester, 'A4'), AppColors.onDarkSurface);
    expect(
      tester.widget<Text>(find.text('A4')).style?.color,
      AppColors.onDarkBody,
    );
  });

  testWidgets('long labels at double text size fit inside 4px padding', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await tester.pumpWidget(_filters(selected: 'Original'));

    expect(tester.takeException(), isNull);
    for (final label in _filterLabels) {
      final chip = tester.getSize(
        find.ancestor(of: find.text(label), matching: find.byType(InkWell)),
      );
      expect(
        tester.getSize(find.text(label)).width,
        lessThanOrEqualTo(chip.width - 8),
      );
      expect(find.bySemanticsLabel(label), findsOneWidget);
    }
    semantics.dispose();
  });

  testWidgets('every filter label shows in full at 320 wide, even selected', (
    tester,
  ) async {
    await loadAppFont();
    for (final selected in _filterLabels) {
      await tester.pumpWidget(_filters(selected: selected));

      for (final label in _filterLabels) {
        final paragraph = tester.renderObject<RenderParagraph>(
          find.text(label),
        );
        expect(paragraph.didExceedMaxLines, isFalse, reason: label);
      }
    }
  });

  testWidgets('chips that do not fit side by side wrap to even rows', (
    tester,
  ) async {
    await loadAppFont();
    phone(tester, width: 320, textScale: 2);
    await tester.pumpWidget(_filters(selected: 'Original', width: 288));

    double y(String label) => tester.getCenter(find.text(label)).dy;
    expect(y('Enhance'), y('Original'));
    expect(y('Gray'), greaterThan(y('Original')));
    expect(y('B&W'), y('Gray'));
    await expectNothingCut(tester);
  });

  group('with the real font', () {
    setUpAll(loadAppFont);

    for (final width in phoneWidths) {
      for (final scale in fineTextScales) {
        testWidgets(
          'at $width px, text scale $scale, every chip reads in full',
          (tester) async {
            phone(tester, width: width, textScale: scale);
            for (final labels in _labelSets) {
              for (final selected in labels) {
                await tester.pumpWidget(
                  host(
                    SizedBox(
                      width: width - 32,
                      child: ChipSelector<String>(
                        options: labels,
                        selected: selected,
                        labelOf: (label) => label,
                        onSelected: (_) {},
                      ),
                    ),
                  ),
                );

                await expectNothingCut(tester);
                for (final label in labels) {
                  final chip = find.ancestor(
                    of: find.text(label),
                    matching: find.byType(InkWell),
                  );
                  expect(tester.getSize(chip).height, greaterThanOrEqualTo(48));
                }
              }
            }
          },
        );
      }
    }
  });
}

const _filterLabels = ['Original', 'Enhance', 'Gray', 'B&W'];

Widget _filters({required String selected, double width = 320}) {
  return host(
    SizedBox(
      width: width,
      child: ChipSelector<String>(
        options: _filterLabels,
        selected: selected,
        labelOf: (label) => label,
        onSelected: (_) {},
      ),
    ),
  );
}

const _labelSets = [
  _filterLabels,
  ['Auto', 'A4', 'Letter', 'Custom'],
];
