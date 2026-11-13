import 'dart:async';
import 'dart:io';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pagescan/core/model/corners.dart';
import 'package:pagescan/core/model/page_size.dart';
import 'package:pagescan/core/model/scan_filter.dart';
import 'package:pagescan/core/model/scan_page.dart';
import 'package:pagescan/export/pdf_export_exception.dart';
import 'package:pagescan/session/scan_session.dart';
import 'package:pagescan/ui/pages_screen.dart';

ScanPage page(String id, ScanFilter filter, {String? rendered}) => ScanPage(
  id: id,
  sourcePath: '/tmp/$id.jpg',
  corners: Corners.inset(),
  filter: filter,
  renderedPath: rendered,
);

Future<void> pumpScreen(
  WidgetTester tester,
  ScanSession session, {
  VoidCallback? onScan,
  ExportCallback? onExport,
  ValueChanged<ScanPage>? onDiscard,
}) => tester.pumpWidget(
  MaterialApp(
    home: PagesScreen(
      session: session,
      onScan: onScan,
      onExport: onExport,
      onDiscard: onDiscard ?? (_) {},
    ),
  ),
);

ScanSession sessionOf(List<String> ids) {
  final session = ScanSession();
  for (final id in ids) {
    session.add(page(id, ScanFilter.original));
  }
  return session;
}

List<String> ids(ScanSession s) => [for (final p in s.pages) p.id];

Finder get exportButton => find.byTooltip('Export PDF');

bool exportEnabled(WidgetTester tester) =>
    tester
        .widget<IconButton>(
          find.widgetWithIcon(IconButton, Icons.picture_as_pdf_outlined),
        )
        .onPressed !=
    null;

Future<String> noExport({
  required int jpegQuality,
  required String fileName,
}) async => '/docs/$fileName.pdf';

void main() {
  testWidgets('shows the empty state when there are no pages', (tester) async {
    await pumpScreen(tester, ScanSession(), onScan: () {});

    expect(find.text('No pages yet'), findsOneWidget);
  });

  testWidgets('tapping scan calls onScan', (tester) async {
    var scans = 0;
    await pumpScreen(tester, ScanSession(), onScan: () => scans++);

    await tester.tap(find.widgetWithText(FloatingActionButton, 'Scan'));

    expect(scans, 1);
  });

  testWidgets('scan is disabled without a handler', (tester) async {
    await pumpScreen(tester, ScanSession());

    final button = tester.widget<FloatingActionButton>(
      find.byType(FloatingActionButton),
    );
    expect(button.onPressed, isNull);
  });

  testWidgets('lists pages in order and follows session changes', (
    tester,
  ) async {
    final session = ScanSession()..add(page('a', ScanFilter.original));
    await pumpScreen(tester, session, onScan: () {});

    expect(find.text('No pages yet'), findsNothing);
    expect(find.text('Page 1'), findsOneWidget);

    session.add(page('b', ScanFilter.blackWhite));
    await tester.pump();

    expect(find.text('Page 2'), findsOneWidget);
    expect(find.text('Black & white'), findsOneWidget);

    session.clear();
    await tester.pump();

    expect(find.text('No pages yet'), findsOneWidget);
  });

  testWidgets('export is disabled without pages', (tester) async {
    await pumpScreen(tester, ScanSession(), onExport: noExport);

    expect(exportEnabled(tester), isFalse);
  });

  testWidgets('export is disabled without a handler', (tester) async {
    await pumpScreen(tester, sessionOf(['a']));

    expect(exportEnabled(tester), isFalse);
  });

  testWidgets('shows the current page size', (tester) async {
    final session = ScanSession();
    await pumpScreen(tester, session);
    expect(find.text('Page size: A4'), findsOneWidget);

    session.setPageSize(CustomPageSize(100, 150));
    await tester.pump();

    expect(find.text('Page size: 100 x 150 mm'), findsOneWidget);
  });

  testWidgets('shows a thumbnail for a rendered page', (tester) async {
    final session = ScanSession()
      ..add(page('a', ScanFilter.original, rendered: '/r/a.jpg'))
      ..add(page('b', ScanFilter.original));
    await pumpScreen(tester, session);

    expect(find.byType(Image), findsOneWidget);
  });

  testWidgets('dragging a page down reorders the session', (tester) async {
    final session = sessionOf(['a', 'b', 'c']);
    await pumpScreen(tester, session);

    final first = tester.getCenter(find.text('Page 1'));
    final gesture = await tester.startGesture(first);
    await tester.pump(kLongPressTimeout + const Duration(milliseconds: 50));
    final rowHeight = tester.getCenter(find.text('Page 2')).dy - first.dy;
    for (var i = 0; i < 6; i++) {
      await gesture.moveBy(Offset(0, rowHeight * 0.2));
      await tester.pump();
    }
    await gesture.up();
    await tester.pumpAndSettle();

    expect(ids(session), ['b', 'a', 'c']);
  });

  testWidgets('delete removes the page and undo restores it in place', (
    tester,
  ) async {
    final session = sessionOf(['a', 'b', 'c']);
    await pumpScreen(tester, session);

    await tester.tap(find.byTooltip('Delete page 2'));
    await tester.pumpAndSettle();
    expect(ids(session), ['a', 'c']);

    await tester.tap(find.text('Undo'));
    await tester.pump();
    expect(ids(session), ['a', 'b', 'c']);
  });

  testWidgets('export sheet passes quality and file name to onExport', (
    tester,
  ) async {
    final calls = <(int, String)>[];
    await pumpScreen(
      tester,
      sessionOf(['a']),
      onExport: ({required jpegQuality, required fileName}) async {
        calls.add((jpegQuality, fileName));
        return '/docs/$fileName.pdf';
      },
    );

    await tester.tap(exportButton);
    await tester.pumpAndSettle();
    expect(find.text('JPEG quality: 80'), findsOneWidget);

    await tester.drag(find.byType(Slider), const Offset(-2000, 0));
    await tester.enterText(find.byType(TextField), 'Receipts');
    await tester.tap(find.widgetWithText(FilledButton, 'Export'));
    await tester.pumpAndSettle();

    expect(calls, [(10, 'Receipts')]);
  });

  testWidgets('shows progress while exporting and the error if it fails', (
    tester,
  ) async {
    final done = Completer<String>();
    await pumpScreen(
      tester,
      sessionOf(['a']),
      onExport: ({required jpegQuality, required fileName}) => done.future,
    );

    await tester.tap(exportButton);
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Export'));
    await tester.pump();

    expect(find.byType(LinearProgressIndicator), findsOneWidget);
    expect(exportEnabled(tester), isFalse);

    done.completeError(const FileSystemException('Disk full'));
    await tester.pump();

    expect(find.byType(LinearProgressIndicator), findsNothing);
    expect(find.textContaining('Disk full'), findsOneWidget);
    expect(exportEnabled(tester), isTrue);
  });

  testWidgets('pages cannot be deleted or reordered while exporting', (
    tester,
  ) async {
    final discarded = <String>[];
    final done = Completer<String>();
    final session = sessionOf(['a', 'b']);
    await pumpScreen(
      tester,
      session,
      onExport: ({required jpegQuality, required fileName}) => done.future,
      onDiscard: (p) => discarded.add(p.id),
    );

    await tester.tap(exportButton);
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Export'));
    await tester.pump();

    await tester.tap(find.byTooltip('Delete page 1'));
    await tester.pump(const Duration(seconds: 10));
    final gesture = await tester.startGesture(
      tester.getCenter(find.text('Page 1')),
    );
    await tester.pump(kLongPressTimeout + const Duration(milliseconds: 50));
    await gesture.moveBy(const Offset(0, 200));
    await gesture.up();
    await tester.pump(const Duration(seconds: 1));

    expect(ids(session), ['a', 'b']);
    expect(discarded, isEmpty);

    done.complete('/docs/x.pdf');
    await tester.pumpAndSettle();
  });

  testWidgets('undo keeps a deleted page from being discarded', (tester) async {
    final discarded = <String>[];
    final session = sessionOf(['a', 'b']);
    await pumpScreen(tester, session, onDiscard: (p) => discarded.add(p.id));

    await tester.tap(find.byTooltip('Delete page 1'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Undo'));
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();

    expect(ids(session), ['a', 'b']);
    expect(discarded, isEmpty);
  });

  testWidgets('a deleted page is discarded once its undo expires', (
    tester,
  ) async {
    final discarded = <String>[];
    await pumpScreen(
      tester,
      sessionOf(['a', 'b']),
      onDiscard: (p) => discarded.add(p.id),
    );

    await tester.tap(find.byTooltip('Delete page 1'));
    await tester.pumpAndSettle();
    expect(discarded, isEmpty);
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();

    expect(discarded, ['a']);
  });

  testWidgets('a second delete discards the first page', (tester) async {
    final discarded = <String>[];
    await pumpScreen(
      tester,
      sessionOf(['a', 'b']),
      onDiscard: (p) => discarded.add(p.id),
    );

    await tester.tap(find.byTooltip('Delete page 1'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Delete page 1'));
    await tester.pumpAndSettle();

    expect(discarded, ['a']);
  });

  testWidgets('the undo snackbar times out', (tester) async {
    await pumpScreen(tester, sessionOf(['a', 'b']));

    await tester.tap(find.byTooltip('Delete page 1'));
    await tester.pumpAndSettle();
    expect(find.text('Undo'), findsOneWidget);

    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
    expect(find.text('Undo'), findsNothing);
  });

  testWidgets('the default file name carries the date and time', (
    tester,
  ) async {
    await pumpScreen(tester, sessionOf(['a']), onExport: noExport);

    await tester.tap(exportButton);
    await tester.pumpAndSettle();

    final name = tester.widget<TextField>(find.byType(TextField)).controller!;
    expect(
      name.text,
      matches(RegExp(r'^Scan \d{4}-\d{2}-\d{2} \d{2}\.\d{2}\.\d{2}$')),
    );
  });

  testWidgets('shows the cleaned file name while typing', (tester) async {
    await pumpScreen(tester, sessionOf(['a']), onExport: noExport);

    await tester.tap(exportButton);
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Receipts');
    await tester.pump();
    expect(find.textContaining('Saved as'), findsNothing);

    await tester.enterText(find.byType(TextField), 'a/b');
    await tester.pump();
    expect(find.text('Saved as a_b.pdf'), findsOneWidget);
  });

  testWidgets('says which file was saved', (tester) async {
    await pumpScreen(tester, sessionOf(['a']), onExport: noExport);

    await tester.tap(exportButton);
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Receipts');
    await tester.tap(find.widgetWithText(FilledButton, 'Export'));
    await tester.pumpAndSettle();

    expect(find.text('Saved Receipts.pdf'), findsOneWidget);
  });

  testWidgets('a share failure reports the PDF as saved', (tester) async {
    await pumpScreen(
      tester,
      sessionOf(['a']),
      onExport: ({required jpegQuality, required fileName}) async =>
          throw PdfShareFailedException(
            '/docs/x.pdf',
            const FileSystemException('no target'),
          ),
    );

    await tester.tap(exportButton);
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Export'));
    await tester.pumpAndSettle();

    expect(find.textContaining('Saved x.pdf, but sharing failed'), findsOne);
    expect(find.textContaining('Export failed'), findsNothing);
  });

  testWidgets('an Error from the export is shown as a failure', (tester) async {
    await pumpScreen(
      tester,
      sessionOf(['a']),
      onExport: ({required jpegQuality, required fileName}) async =>
          throw StateError('isolate died'),
    );

    await tester.tap(exportButton);
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Export'));
    await tester.pumpAndSettle();

    expect(find.byType(LinearProgressIndicator), findsNothing);
    expect(find.textContaining('Export failed'), findsOne);
    expect(find.textContaining('isolate died'), findsOne);
  });
}
