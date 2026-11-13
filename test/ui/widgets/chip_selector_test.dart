import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pagescan/ui/theme/tokens.dart';
import 'package:pagescan/ui/widgets/chip_selector.dart';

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
    await _loadAppFont();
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
}

Future<void> _loadAppFont() async {
  await (FontLoader(AppType.fontFamily)
        ..addFont(rootBundle.load('assets/fonts/PlusJakartaSans-Medium.ttf'))
        ..addFont(rootBundle.load('assets/fonts/PlusJakartaSans-Bold.ttf')))
      .load();
}

const _filterLabels = ['Original', 'Enhance', 'Gray', 'B&W'];

Widget _filters({required String selected}) {
  return host(
    SizedBox(
      width: 320,
      child: ChipSelector<String>(
        options: _filterLabels,
        selected: selected,
        labelOf: (label) => label,
        onSelected: (_) {},
      ),
    ),
  );
}
