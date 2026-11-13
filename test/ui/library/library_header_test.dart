import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pagescan/ui/library/library_header.dart';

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
}
