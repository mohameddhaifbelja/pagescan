import 'package:flutter/material.dart';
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
  });

  testWidgets('dark chips are white when selected, on-dark otherwise', (
    tester,
  ) async {
    await tester.pumpWidget(
      _selector(selected: _Size.auto, tone: AppTone.dark),
    );

    expect(_fill(tester, 'Auto'), AppColors.onDark);
    expect(_fill(tester, 'A4'), AppColors.onDarkSurface);
    expect(
      tester.widget<Text>(find.text('A4')).style?.color,
      AppColors.onDarkBody,
    );
  });
}
