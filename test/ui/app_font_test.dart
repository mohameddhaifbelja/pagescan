import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'app_font.dart';
import 'widgets/host.dart';

void main() {
  testWidgets('the cut check sees text an ancestor clip hides', (tester) async {
    await tester.pumpWidget(
      host(
        ClipRect(
          child: SizedBox(
            width: 40,
            height: 20,
            child: const OverflowBox(
              maxWidth: 200,
              alignment: Alignment.centerLeft,
              child: Text('Hidden words'),
            ),
          ),
        ),
      ),
    );

    await expectLater(expectNothingCut(tester), throwsA(isA<TestFailure>()));
  });

  testWidgets('the cut check sees a tap target under 48 px', (tester) async {
    await tester.pumpWidget(
      host(
        GestureDetector(
          onTap: () {},
          child: const SizedBox(width: 40, height: 40, child: Text('Go')),
        ),
      ),
    );

    await expectLater(expectNothingCut(tester), throwsA(isA<TestFailure>()));
  });

  testWidgets('the cut check passes whole text on a 48 px target', (
    tester,
  ) async {
    await tester.pumpWidget(
      host(
        GestureDetector(
          onTap: () {},
          child: const SizedBox(width: 48, height: 48, child: Text('Go')),
        ),
      ),
    );

    await expectNothingCut(tester);
  });
}
