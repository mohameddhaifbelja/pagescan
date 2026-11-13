import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pagescan/export/document_exporter.dart';
import 'package:pagescan/ui/export/export_done_screen.dart';
import 'package:pagescan/ui/theme/app_theme.dart';

const pdf = (format: ExportFormat.pdf, paths: ['/x/Rent.pdf'], pageCount: 5);
const images = (
  format: ExportFormat.images,
  paths: ['/x/Rent-1.jpg', '/x/Rent-2.jpg'],
  pageCount: 2,
);

Future<List<String>> pump(
  WidgetTester tester, {
  ExportedFiles files = pdf,
  ExportDestination destination = ExportDestination.shared,
}) async {
  final taps = <String>[];
  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.light,
      home: ExportDoneScreen(
        files: files,
        fileName: 'Rent contract',
        destination: destination,
        onShareAgain: () => taps.add('share again'),
        onScanAnother: () => taps.add('scan'),
        onBackToScans: () => taps.add('library'),
      ),
    ),
  );
  return taps;
}

void main() {
  testWidgets('after sharing a PDF it says so and sums up the file', (
    tester,
  ) async {
    await pump(tester);

    expect(find.text('Shared, crisp and flat'), findsOneWidget);
    expect(
      find.text(
        'Your document is saved here too, so you can share it again any time.',
      ),
      findsOneWidget,
    );
    expect(find.text('Rent contract.pdf'), findsOneWidget);
    expect(find.text('5 pages · one PDF'), findsOneWidget);
  });

  testWidgets('after saving images it points to Downloads', (tester) async {
    await pump(tester, files: images, destination: ExportDestination.downloads);

    expect(find.text('Saved to Downloads'), findsOneWidget);
    expect(find.textContaining('Downloads folder'), findsOneWidget);
    expect(find.text('Rent contract'), findsOneWidget);
    expect(find.text('2 images'), findsOneWidget);
  });

  testWidgets('one page is singular', (tester) async {
    await pump(
      tester,
      files: (format: ExportFormat.pdf, paths: ['/x/a.pdf'], pageCount: 1),
    );

    expect(find.text('1 page · one PDF'), findsOneWidget);
  });

  testWidgets('each button calls its own callback', (tester) async {
    final taps = await pump(tester);

    await tester.ensureVisible(find.text('Share again'));
    await tester.tap(find.text('Share again'));
    await tester.tap(find.text('Scan something else'));
    await tester.tap(find.text('Back to your scans'));

    expect(taps, ['share again', 'scan', 'library']);
  });

  testWidgets('fits a small phone without overflow', (tester) async {
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await pump(tester);

    expect(tester.takeException(), isNull);
  });
}
