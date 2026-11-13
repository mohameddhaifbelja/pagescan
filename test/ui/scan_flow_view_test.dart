import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pagescan/core/model/page_size.dart';
import 'package:pagescan/core/pdf_exporter.dart';
import 'package:pagescan/export/pdf_export_service.dart';
import 'package:pagescan/ui/scan_flow_view.dart';

import '../scan_flow_test.dart';

typedef ExportCall = ({List<String> paths, int jpegQuality});

class FakeExporter implements PdfExporter {
  final calls = <ExportCall>[];

  /// While set and not completed, an export does not finish.
  Completer<void>? hold;

  @override
  Future<void> export({
    required List<String> pageImagePaths,
    required PageSize pageSize,
    required int jpegQuality,
    required String outputPath,
  }) async {
    calls.add((paths: pageImagePaths, jpegQuality: jpegQuality));
    await hold?.future;
  }
}

/// Lets real file IO and image decoding run until [done] holds.
Future<void> settle(WidgetTester tester, bool Function() done) async {
  for (var i = 0; i < 200 && !done(); i++) {
    await tester.runAsync(
      () => Future<void>.delayed(Duration(milliseconds: 5)),
    );
    await tester.pump();
  }
  expect(done(), isTrue, reason: 'settled');
}

/// A real decodable photo, so the crop screen enables Confirm.
Future<void> writePhoto(String path) async {
  final image = await createTestImage(width: 60, height: 80);
  final png = await image.toByteData(format: ui.ImageByteFormat.png);
  await File(path).writeAsBytes(png!.buffer.asUint8List());
}

void main() {
  late Harness h;
  late FakeExporter exporter;

  setUp(() async {
    h = Harness(await Directory.systemTemp.createTemp('scan_flow_view'));
    exporter = FakeExporter();
    await writePhoto(h.cachePhoto);
  });

  tearDown(() => h.root.delete(recursive: true));

  Future<void> pumpView(WidgetTester tester) => tester.pumpWidget(
    MaterialApp(
      home: ScanFlowView(
        flow: h.flow,
        exportService: PdfExportService(
          exporter: exporter,
          documentsDirectory: () async => h.root,
          share: (_) async {},
        ),
      ),
    ),
  );

  /// The crop screen is up with its photo decoded.
  bool Function() cropReady(WidgetTester tester) => () {
    final confirm = find.widgetWithText(FilledButton, 'Confirm');
    return confirm.evaluate().isNotEmpty &&
        tester.widget<FilledButton>(confirm).onPressed != null;
  };

  Future<void> captureAndConfirm(WidgetTester tester) async {
    await tester.tap(find.text('Scan'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Take picture'));
    await settle(tester, cropReady(tester));
    await tester.tap(find.text('Confirm'));
    await settle(tester, () => h.session.pages.isNotEmpty);
  }

  testWidgets('a scan closes the camera under the crop screen and adds a '
      'page', (tester) async {
    await pumpView(tester);
    await tester.tap(find.text('Scan'));
    await tester.pumpAndSettle();
    expect(h.cameras.single.isOpen, isTrue);

    await tester.tap(find.byTooltip('Take picture'));
    await settle(tester, cropReady(tester));
    expect(h.cameras.single.isOpen, isFalse);

    await tester.tap(find.text('Confirm'));
    await settle(tester, () => h.session.pages.isNotEmpty);
    await tester.pumpAndSettle();
    expect(find.text('Page 1'), findsOneWidget);
    expect(h.session.pages, hasLength(1));
  });

  testWidgets('a detector error is shown over a reopened camera', (
    tester,
  ) async {
    h.detector.error = StateError('boom');
    await pumpView(tester);
    await tester.tap(find.text('Scan'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Take picture'));
    await settle(tester, () => h.cameras.length == 2);
    await tester.pumpAndSettle();

    expect(find.textContaining('boom'), findsOneWidget);
    expect(h.cameras.last.isOpen, isTrue);
  });

  /// Records the app asking Android to close it.
  List<String> recordExits(WidgetTester tester) {
    final exits = <String>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'SystemNavigator.pop') exits.add(call.method);
        return null;
      },
    );
    return exits;
  }

  testWidgets('back on an empty document exits without asking', (tester) async {
    final exits = recordExits(tester);
    await pumpView(tester);

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();

    expect(find.byType(AlertDialog), findsNothing);
    expect(exits, hasLength(1));
  });

  testWidgets('back with pages asks first and Keep keeps them', (tester) async {
    final exits = recordExits(tester);
    await pumpView(tester);
    await captureAndConfirm(tester);
    await tester.pumpAndSettle();

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('Discard 1 page?'), findsOneWidget);

    await tester.tap(find.text('Keep'));
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsNothing);
    expect(find.text('Page 1'), findsOneWidget);
    expect(exits, isEmpty);
  });

  testWidgets('Discard on back exits the app', (tester) async {
    final exits = recordExits(tester);
    await pumpView(tester);
    await captureAndConfirm(tester);
    await tester.pumpAndSettle();

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    await tester.tap(find.text('Discard'));
    await tester.pumpAndSettle();

    expect(exits, hasLength(1));
  });

  testWidgets('Scan after a delete discards the deleted page\'s files', (
    tester,
  ) async {
    await pumpView(tester);
    await captureAndConfirm(tester);
    await tester.pumpAndSettle();
    final page = h.session.pages.single;
    final files = [File(page.sourcePath), File(page.renderedPath!)];
    expect(files.every((f) => f.existsSync()), isTrue);

    await tester.tap(find.byTooltip('Delete page 1'));
    await tester.pump();
    await tester.tap(find.text('Scan'));
    await settle(tester, () => files.every((f) => !f.existsSync()));
  });

  testWidgets('back after deleting the only page exits without asking', (
    tester,
  ) async {
    final exits = recordExits(tester);
    await pumpView(tester);
    await captureAndConfirm(tester);
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Delete page 1'));
    await tester.pump();
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();

    expect(find.byType(AlertDialog), findsNothing);
    expect(exits, hasLength(1));
  });

  testWidgets('back from the camera returns to the pages', (tester) async {
    await pumpView(tester);
    await tester.tap(find.text('Scan'));
    await tester.pumpAndSettle();

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();

    expect(find.text('No pages yet'), findsOneWidget);
    expect(h.cameras.single.isOpen, isFalse);
  });

  testWidgets('the camera close button returns to the pages', (tester) async {
    await pumpView(tester);
    await tester.tap(find.text('Scan'));
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Close camera'));
    await tester.pumpAndSettle();

    expect(find.text('No pages yet'), findsOneWidget);
    expect(h.cameras.single.isOpen, isFalse);
  });

  testWidgets('export passes the rendered pages to the exporter', (
    tester,
  ) async {
    await pumpView(tester);
    await captureAndConfirm(tester);

    await tester.tap(find.byTooltip('Export PDF'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Export'));
    await settle(tester, () => exporter.calls.isNotEmpty);

    expect(exporter.calls.single.paths, [h.session.pages.single.renderedPath]);
    expect(exporter.calls.single.jpegQuality, 80);
  });

  testWidgets('Scan is disabled while an export runs', (tester) async {
    exporter.hold = Completer<void>();
    await pumpView(tester);
    await captureAndConfirm(tester);

    await tester.tap(find.byTooltip('Export PDF'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Export'));
    await settle(tester, () => exporter.calls.isNotEmpty);
    await tester.pump(const Duration(seconds: 1));
    await tester.tap(find.text('Scan'));
    await tester.pump(const Duration(seconds: 1));

    expect(find.byTooltip('Take picture'), findsNothing);
    expect(find.text('Page 1'), findsOneWidget);
    expect(
      tester
          .widget<IconButton>(
            find.widgetWithIcon(IconButton, Icons.delete_outline),
          )
          .onPressed,
      isNull,
    );

    exporter.hold!.complete();
    await settle(
      tester,
      () => find.textContaining('Saved').evaluate().isNotEmpty,
    );
  });
}
