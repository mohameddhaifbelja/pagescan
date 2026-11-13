import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pagescan/ui/export/segmented_track.dart';

import '../widgets/host.dart';

void main() {
  Future<List<String>> pumpTrack(
    WidgetTester tester, {
    bool enabled = true,
  }) async {
    final picks = <String>[];
    await tester.pumpWidget(
      host(
        SizedBox(
          width: 200,
          child: SegmentedTrack<String>(
            options: const ['PDF', 'Images'],
            selected: 'PDF',
            labelOf: (o) => o,
            onSelected: enabled ? picks.add : null,
          ),
        ),
      ),
    );
    return picks;
  }

  testWidgets('marks the selected segment and reports taps', (tester) async {
    final picks = await pumpTrack(tester);

    await tester.tap(find.text('Images'));

    expect(picks, ['Images']);
    expect(
      tester.getSemantics(find.text('PDF')),
      matchesSemantics(
        isSelected: true,
        hasSelectedState: true,
        isButton: true,
        hasEnabledState: true,
        isEnabled: true,
        hasTapAction: true,
        label: 'PDF',
        isFocusable: true,
        hasFocusAction: true,
      ),
    );
  });

  testWidgets('a disabled track ignores taps', (tester) async {
    final picks = await pumpTrack(tester, enabled: false);

    await tester.tap(find.text('Images'));

    expect(picks, isEmpty);
  });

  testWidgets('every segment is a 48 high tap target', (tester) async {
    await pumpTrack(tester);

    expect(tester.getSize(find.byType(InkWell).first).height, 48);
  });
}
