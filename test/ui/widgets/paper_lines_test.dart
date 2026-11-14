import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pagescan/ui/widgets/paper_lines.dart';

import 'host.dart';

void main() {
  testWidgets('rules 2 px lines every 12 px inside the margin', (tester) async {
    await tester.pumpWidget(
      host(
        const SizedBox(
          width: 100,
          height: 40,
          child: PaperLines(margin: EdgeInsets.all(10)),
        ),
      ),
    );

    final lines = tester.renderObject(find.byType(CustomPaint).last);
    expect(
      lines,
      paints
        ..rect(rect: const Rect.fromLTWH(10, 10, 80, 2))
        ..rect(rect: const Rect.fromLTWH(10, 22, 80, 2)),
    );
    expect(lines, paintsExactlyCountTimes(#drawRect, 2));
  });

  testWidgets('by default keeps 24 px top and bottom and 16 px at the sides', (
    tester,
  ) async {
    await tester.pumpWidget(
      host(const SizedBox(width: 100, height: 100, child: PaperLines())),
    );

    expect(
      tester.renderObject(find.byType(CustomPaint).last),
      paints..rect(rect: const Rect.fromLTWH(16, 24, 68, 2)),
    );
  });
}
