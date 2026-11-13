import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pagescan/ui/widgets/tap_surface.dart';

import 'host.dart';

void main() {
  testWidgets('a long press reaches the surface and screen readers', (
    tester,
  ) async {
    final calls = <String>[];
    await tester.pumpWidget(
      host(
        TapSurface(
          decoration: const BoxDecoration(),
          onPressed: () => calls.add('tap'),
          onLongPress: () => calls.add('long'),
          semanticLabel: 'Receipt',
          excludeSemantics: true,
          child: const Text('inner'),
        ),
      ),
    );
    await tester.longPress(find.text('inner'));
    expect(calls, ['long']);
    final node = tester.getSemantics(find.byType(TapSurface));
    expect(node.label, 'Receipt');
    expect(node.childrenCount, 0);
    final data = node.getSemanticsData();
    expect(data.hasAction(SemanticsAction.tap), true);
    expect(data.hasAction(SemanticsAction.longPress), true);
  });
}
