import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pagescan/app/page_edit_page.dart';
import 'package:pagescan/core/model/corners.dart';
import 'package:pagescan/core/model/page_outline.dart';
import 'package:pagescan/core/model/page_size_choice.dart';
import 'package:pagescan/detect/opencv_page_detector.dart';
import 'package:pagescan/flatten/raster_io.dart';
import 'package:pagescan/ui/editor/outline_editor_screen.dart';

import 'app_fakes.dart';

void main() {
  late Directory dir;
  late SwitchDetector detector;
  late List<String> calls;

  /// What onConfirm does; it records the call first.
  late Future<void> Function() confirm;

  setUp(() {
    dir = Directory.systemTemp.createTempSync('page_edit');
    detector = SwitchDetector();
    calls = [];
    confirm = () async {};
  });
  tearDown(() => dir.deleteSync(recursive: true));

  Future<void> pump(WidgetTester tester, {PageOutline? outline}) async {
    tester.view
      ..physicalSize = const Size(390, 844)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final photo = photoIn(dir, 'shot');
    await tester.runAsync(() => precache(photo));
    await tester.pumpWidget(
      MaterialApp(
        home: PageEditPage(
          photoPath: photo,
          detector: detector,
          outline: outline,
          pageSize: const AutoPageSize(),
          pageLabel: 'Adjust page 2',
          onConfirm: (_, _) {
            calls.add('confirm');
            return confirm();
          },
          onRetake: () => calls.add('retake'),
          onBack: () => calls.add('back'),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> flatten(WidgetTester tester) async {
    await tester.tap(find.text('Flatten page'));
    await tester.pumpAndSettle();
  }

  testWidgets('looks for the page, then edits what it found', (tester) async {
    await pump(tester);

    expect(detector.calls, 1);
    expect(find.text('Adjust page 2'), findsOneWidget);
    expect(find.text('Edges found for you'), findsOneWidget);
    await flatten(tester);
    expect(calls, ['confirm']);
  });

  testWidgets('a given outline is edited without looking', (tester) async {
    await pump(tester, outline: PageOutline(Corners.inset()));

    expect(detector.calls, 0);
    expect(find.text('Edges found for you'), findsNothing);
  });

  testWidgets('a photo detection cannot read says so and opens the editor', (
    tester,
  ) async {
    detector.failure = UnreadableImageException('shot');

    await pump(tester);

    expect(
      find.text(
        'Could not look for the page in this photo. Drag the corners yourself.',
      ),
      findsOneWidget,
    );
    expect(find.byType(OutlineEditorScreen), findsOneWidget);
  });

  testWidgets('a throw on detect again shows the no-page message', (
    tester,
  ) async {
    await pump(tester);
    detector.failure = const FormatException('isolate died');

    await tester.tap(find.bySemanticsLabel('Find edges again'));
    await tester.pumpAndSettle();

    expect(
      find.text('No page found. Drag the corners yourself.'),
      findsOneWidget,
    );
  });

  testWidgets('a photo over the pixel cap says so and stays to retry', (
    tester,
  ) async {
    await pump(tester);
    confirm = () async => throw const FlattenException(
      FlattenFailure.sourceUndecodable,
      'over the cap',
    );

    await flatten(tester);

    expect(
      find.text('This photo is too large or cannot be read. Retake the page.'),
      findsOneWidget,
    );
    expect(find.byType(OutlineEditorScreen), findsOneWidget);
    ScaffoldMessenger.of(
      tester.element(find.byType(OutlineEditorScreen)),
    ).clearSnackBars();
    await tester.pumpAndSettle();
    confirm = () async {};
    await flatten(tester);
    expect(calls, ['confirm', 'confirm']);
  });

  testWidgets('a full disk says so', (tester) async {
    await pump(tester);
    confirm = () async => throw const FileSystemException('No space left');

    await flatten(tester);

    expect(
      find.text(
        'Could not save the page. Check there is free space and try again.',
      ),
      findsOneWidget,
    );
  });

  testWidgets('taps and back while a page saves are ignored', (tester) async {
    await pump(tester);
    final saving = Completer<void>();
    confirm = () => saving.future;

    await tester.tap(find.text('Flatten page'));
    await tester.pump();
    await tester.tap(find.text('Flatten page'), warnIfMissed: false);
    await tester.binding.handlePopRoute();
    await tester.pump();
    saving.complete();
    await tester.pumpAndSettle();

    expect(calls, ['confirm']);
  });

  testWidgets('system back leaves like the back button', (tester) async {
    await pump(tester);

    await tester.binding.handlePopRoute();
    await tester.pump();

    expect(calls, ['back']);
  });
}
