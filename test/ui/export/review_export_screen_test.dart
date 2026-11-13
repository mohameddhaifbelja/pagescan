import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pagescan/core/document_store.dart';
import 'package:pagescan/core/model/page_size.dart';
import 'package:pagescan/core/model/page_size_choice.dart';
import 'package:pagescan/core/model/scan_document.dart';
import 'package:pagescan/export/document_exporter.dart';
import 'package:pagescan/export/export_exception.dart';
import 'package:pagescan/testing/fakes.dart';
import 'package:pagescan/ui/export/export_done_screen.dart';
import 'package:pagescan/ui/export/export_flow.dart';
import 'package:pagescan/ui/export/page_size_field.dart';
import 'package:pagescan/ui/export/review_export_screen.dart';
import 'package:pagescan/ui/theme/app_theme.dart';
import 'package:pagescan/ui/widgets/buttons.dart';

import 'export_fakes.dart';

late Directory tmp;
late FakeExport export;
late FakeSharer sharer;
late FakeSaver saver;
late List<ExportDone> done;

Future<void> pump(
  WidgetTester tester, {
  ScanDocument? document,
  DocumentStore? store,
  Size screen = const Size(390, 844),
}) async {
  tester.view.physicalSize = screen;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.light,
      home: ReviewExportScreen(
        document: document ?? documentOf(3),
        store: store ?? InMemoryDocumentStore(),
        flattener: FakePageFlattener(),
        export: export.call,
        sharer: sharer,
        saver: saver,
        previewDirectory: tmp,
        onBack: () {},
        onDone: done.add,
      ),
    ),
  );
}

VoidCallback? shareButton(WidgetTester tester) =>
    tester.widget<PrimaryButton>(find.byType(PrimaryButton)).onPressed;

Future<void> tapText(WidgetTester tester, String text) async {
  await tester.tap(find.text(text));
  await tester.pumpAndSettle();
}

Future<void> choosePageSize(WidgetTester tester, String option) async {
  await tester.ensureVisible(find.byType(PageSizeField));
  await tester.tap(find.byType(PageSizeField));
  await tester.pumpAndSettle();
  await tapText(tester, option);
}

void main() {
  setUp(() {
    tmp = Directory.systemTemp.createTempSync('review_test');
    export = FakeExport();
    sharer = FakeSharer();
    saver = FakeSaver();
    done = [];
  });
  tearDown(() => tmp.deleteSync(recursive: true));

  testWidgets('opens on the document name as a PDF of its own page size', (
    tester,
  ) async {
    await pump(tester);

    expect(find.text('Looks good?'), findsOneWidget);
    expect(
      find.text('Swipe through all 3 pages before sending'),
      findsOneWidget,
    );
    expect(find.widgetWithText(TextField, 'Rent contract'), findsOneWidget);
    expect(find.text('.pdf'), findsOneWidget);
    expect(find.text('Auto'), findsOneWidget);
    expect(find.text('Share PDF'), findsOneWidget);
  });

  testWidgets('Images changes the suffix and the share label', (tester) async {
    await pump(tester);

    await tapText(tester, 'Images');

    expect(find.text('.jpg'), findsOneWidget);
    expect(find.text('Share images'), findsOneWidget);
  });

  testWidgets('sharing exports what the user chose and reports done', (
    tester,
  ) async {
    await pump(tester);
    await tester.enterText(find.byType(TextField), 'Bills/2026');
    await tapText(tester, 'Images');

    await tapText(tester, 'Share images');

    expect(
      (export.calls.single.fileName, export.calls.single.format),
      ('Bills/2026', ExportFormat.images),
    );
    expect(sharer.shared, [exported]);
    expect(done.single.fileName, 'Bills_2026');
    expect(done.single.destination, ExportDestination.shared);
  });

  testWidgets('shows progress with controls off, and Cancel stops the export', (
    tester,
  ) async {
    final finish = Completer<ExportedFiles>();
    export.next = (onPage) {
      onPage!(2, 3);
      return finish.future;
    };
    await pump(tester);

    await tester.tap(find.text('Share PDF'));
    await tester.pump();

    expect(find.text('Preparing page 2 of 3'), findsOneWidget);
    expect(shareButton(tester), isNull);
    expect(tester.widget<TextField>(find.byType(TextField)).enabled, isFalse);

    await tester.tap(find.text('Cancel'));
    expect(export.calls.single.cancellation!.isCancelled, isTrue);
    finish.completeError(const ExportCancelledException());
    await tester.pumpAndSettle();

    expect(find.text('Preparing page 2 of 3'), findsNothing);
    expect(shareButton(tester), isNotNull);
    expect(sharer.shared, isEmpty);
  });

  testWidgets('a failure is said in plain words and Try again retries', (
    tester,
  ) async {
    export.next = (_) async => throw PageRenderException(2, 'decoder');
    await pump(tester);

    await tapText(tester, 'Share PDF');
    expect(find.text('Page 2 could not be prepared.'), findsOneWidget);

    export.next = (_) async => exported;
    await tapText(tester, 'Try again');

    expect(export.calls, hasLength(2));
    expect(done, hasLength(1));
    expect(find.text('Page 2 could not be prepared.'), findsNothing);
  });

  testWidgets('a new page size is saved to the document', (tester) async {
    final store = InMemoryDocumentStore();
    final doc = await store.save(documentOf(2));
    await pump(tester, document: doc, store: store);

    await choosePageSize(tester, 'A4');

    expect((await store.get(doc.id))!.pageSize, const FixedPageSize(A4()));
    expect(find.text('A4'), findsOneWidget);
  });

  testWidgets('Save puts the files in Downloads', (tester) async {
    await pump(tester);

    await tapText(tester, 'Save');

    expect(saver.saved, [exported]);
    expect(done.single.destination, ExportDestination.downloads);
  });

  testWidgets('fits a small phone without overflow', (tester) async {
    await pump(tester, screen: const Size(360, 640));

    expect(tester.takeException(), isNull);
    expect(find.text('Share PDF'), findsOneWidget);
  });
}
