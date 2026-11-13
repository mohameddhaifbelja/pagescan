import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:pagescan/export/pdf_export_service.dart';
import 'package:pagescan/main.dart';

import 'scan_flow_test.dart';
import 'ui/scan_flow_view_test.dart';

void main() {
  testWidgets('app opens on the empty pages screen', (tester) async {
    final h = Harness(Directory.systemTemp.createTempSync('app_test'));
    addTearDown(() => h.root.deleteSync(recursive: true));
    await tester.pumpWidget(
      PagescanApp(
        flow: h.flow,
        exportService: PdfExportService(
          exporter: FakeExporter(),
          documentsDirectory: () async => Directory.systemTemp,
          share: (_) async {},
        ),
      ),
    );

    expect(find.text('No pages yet'), findsOneWidget);
  });
}
