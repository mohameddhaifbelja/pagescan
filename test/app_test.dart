import 'package:flutter_test/flutter_test.dart';
import 'package:pagescan/main.dart';
import 'package:pagescan/session/scan_session.dart';

void main() {
  testWidgets('app opens on the empty pages screen', (tester) async {
    await tester.pumpWidget(PagescanApp(session: ScanSession()));

    expect(find.text('No pages yet'), findsOneWidget);
  });
}
