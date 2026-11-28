import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pagescan/ui/library/library_header.dart';

import '../app_font.dart';
import '../widgets/host.dart';

void main() {
  testWidgets('settings shows only with a handler and fires it', (
    tester,
  ) async {
    var opened = 0;
    await tester.pumpWidget(
      host(LibraryHeader(onSettings: () => opened++, search: null)),
    );
    expect(find.text('Your scans'), findsOneWidget);
    await tester.tap(find.bySemanticsLabel('Settings'));
    expect(opened, 1);

    await tester.pumpWidget(
      host(const LibraryHeader(onSettings: null, search: null)),
    );
    expect(find.bySemanticsLabel('Settings'), findsNothing);
  });

  testWidgets('the search field is labelled and types into its controller', (
    tester,
  ) async {
    final controller = TextEditingController();
    final focus = FocusNode();
    addTearDown(controller.dispose);
    addTearDown(focus.dispose);
    await tester.pumpWidget(
      host(
        LibraryHeader(
          onSettings: null,
          search: LibrarySearchField(controller: controller, focusNode: focus),
        ),
      ),
    );
    expect(find.bySemanticsLabel('Search by name'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'lease');
    expect(controller.text, 'lease');
  });

  group('with the real font', () {
    setUpAll(loadAppFont);

    testWidgets('a typed query drops the two-line hint height', (tester) async {
      final controller = TextEditingController();
      final focus = FocusNode();
      addTearDown(controller.dispose);
      addTearDown(focus.dispose);
      phone(tester, width: 320, textScale: 2);
      await tester.pumpWidget(
        host(
          SizedBox(
            width: 320,
            child: LibraryHeader(
              onSettings: () {},
              search: LibrarySearchField(
                controller: controller,
                focusNode: focus,
              ),
            ),
          ),
        ),
      );
      final empty = tester.getSize(find.byType(TextField)).height;

      await tester.enterText(find.byType(TextField), 'lease');
      await tester.pump();

      expect(tester.getSize(find.byType(TextField)).height, lessThan(empty));
    });

    for (final width in phoneWidths) {
      for (final scale in textScales) {
        testWidgets('at $width px, text scale $scale, the hint reads in full', (
          tester,
        ) async {
          final controller = TextEditingController();
          final focus = FocusNode();
          addTearDown(controller.dispose);
          addTearDown(focus.dispose);
          phone(tester, width: width, textScale: scale);
          await tester.pumpWidget(
            host(
              SizedBox(
                width: width,
                child: LibraryHeader(
                  onSettings: () {},
                  search: LibrarySearchField(
                    controller: controller,
                    focusNode: focus,
                  ),
                ),
              ),
            ),
          );

          await expectNothingCut(tester, within: find.byType(TextField));
        });
      }
    }
  });
}
