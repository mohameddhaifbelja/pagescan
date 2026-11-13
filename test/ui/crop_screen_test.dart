import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pagescan/core/model/corners.dart';
import 'package:pagescan/core/model/norm_point.dart';
import 'package:pagescan/core/model/page_size.dart';
import 'package:pagescan/core/model/scan_filter.dart';
import 'package:pagescan/ui/crop_screen.dart';

typedef Confirmed = ({Corners corners, PageSize pageSize, ScanFilter filter});

class Harness {
  final confirmed = <Confirmed>[];
  int retakes = 0;
}

Future<String> writePng(int width, int height) async {
  final image = await createTestImage(width: width, height: height);
  final png = await image.toByteData(format: ui.ImageByteFormat.png);
  final dir = await Directory.systemTemp.createTemp('crop_test');
  final file = File('${dir.path}/page.png');
  await file.writeAsBytes(png!.buffer.asUint8List());
  return file.path;
}

/// Decodes the photo into the image cache, so the screen gets it synchronously.
Future<void> precache(String path) async {
  final done = Completer<void>();
  final stream = FileImage(File(path)).resolve(ImageConfiguration.empty);
  final listener = ImageStreamListener(
    (info, _) => done.complete(),
    onError: (e, _) => done.completeError(e),
  );
  stream.addListener(listener);
  await done.future;
  stream.removeListener(listener);
}

Future<Harness> pumpCrop(
  WidgetTester tester, {
  ScanFilter initialFilter = ScanFilter.original,
}) async {
  final path = (await tester.runAsync(() async {
    final p = await writePng(200, 400);
    await precache(p);
    return p;
  }))!;
  final h = Harness();
  await tester.pumpWidget(
    MaterialApp(
      home: CropScreen(
        imagePath: path,
        initialCorners: Corners.inset(),
        initialPageSize: const A4(),
        initialFilter: initialFilter,
        onConfirm: ({required corners, required pageSize, required filter}) => h
            .confirmed
            .add((corners: corners, pageSize: pageSize, filter: filter)),
        onRetake: () => h.retakes++,
      ),
    ),
  );
  await tester.pump();
  return h;
}

Finder corner(int i) => find.byKey(Key('corner-$i'));
Rect imageRect(WidgetTester tester) =>
    tester.getRect(find.byKey(const Key('crop-image')));
FilledButton confirmButton(WidgetTester tester) =>
    tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'Confirm'));

Future<void> drag(WidgetTester tester, int i, Offset by) async {
  await tester.dragFrom(tester.getCenter(corner(i)), by);
  await tester.pump();
}

Future<Confirmed> confirm(WidgetTester tester, Harness h) async {
  await tester.tap(find.text('Confirm'));
  await tester.pump();
  return h.confirmed.single;
}

void main() {
  testWidgets('shows the photo fitted with the initial corners', (
    tester,
  ) async {
    await pumpCrop(tester);

    final rect = imageRect(tester);
    expect(rect.height / rect.width, closeTo(2, 0.01));
    expect(
      tester.getCenter(corner(0)),
      offsetMoreOrLessEquals(
        rect.topLeft + rect.size.bottomRight(Offset.zero) * 0.1,
      ),
    );
  });

  testWidgets('dragging a handle moves that corner in onConfirm', (
    tester,
  ) async {
    final h = await pumpCrop(tester);
    final rect = imageRect(tester);

    await drag(tester, 0, const Offset(30, 40));
    final result = await confirm(tester, h);

    final tl = result.corners.topLeft;
    expect(tl.x, closeTo(0.1 + 30 / rect.width, 0.005));
    expect(tl.y, closeTo(0.1 + 40 / rect.height, 0.005));
    expect(result.corners.bottomRight, Corners.inset().bottomRight);
  });

  testWidgets('shows the loupe only while dragging', (tester) async {
    await pumpCrop(tester);

    final gesture = await tester.startGesture(tester.getCenter(corner(2)));
    await gesture.moveBy(const Offset(-30, -30));
    await tester.pump();
    expect(find.byType(RawMagnifier), findsOneWidget);

    await gesture.up();
    await tester.pump();
    expect(find.byType(RawMagnifier), findsNothing);
  });

  testWidgets('a non-convex quad disables Confirm and says why', (
    tester,
  ) async {
    await pumpCrop(tester);
    final rect = imageRect(tester);

    expect(find.textContaining('Corners overlap'), findsNothing);
    await drag(tester, 0, Offset(rect.width * 0.85, rect.height * 0.85));

    expect(confirmButton(tester).onPressed, isNull);
    expect(
      find.text('Corners overlap. Drag them apart to confirm.'),
      findsOneWidget,
    );
  });

  testWidgets('the overlap message never resizes the photo', (tester) async {
    tester.view.physicalSize = const Size(720, 1136);
    tester.view.devicePixelRatio = 2;
    tester.platformDispatcher.textScaleFactorTestValue = 1.3;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await pumpCrop(tester);
    final before = imageRect(tester);

    await drag(tester, 0, Offset(before.width * 0.85, before.height * 0.85));

    expect(find.textContaining('Corners overlap'), findsOneWidget);
    expect(imageRect(tester), before);
  });

  testWidgets('handles stay inside the image', (tester) async {
    final h = await pumpCrop(tester);
    final rect = imageRect(tester);

    await drag(tester, 0, const Offset(-500, -500));

    expect(tester.getCenter(corner(0)), rect.topLeft);
    expect((await confirm(tester, h)).corners.topLeft, const NormPoint(0, 0));
  });

  testWidgets('page size and filter choices reach onConfirm', (tester) async {
    final h = await pumpCrop(tester);

    await tester.tap(find.text('Letter'));
    await tester.tap(find.text('Gray'));
    await tester.pump();
    final result = await confirm(tester, h);

    expect(result.pageSize, const Letter());
    expect(result.filter, ScanFilter.grayscale);
  });

  testWidgets('starts on the initial filter', (tester) async {
    final h = await pumpCrop(tester, initialFilter: ScanFilter.blackWhite);

    expect((await confirm(tester, h)).filter, ScanFilter.blackWhite);
  });

  testWidgets('a custom size is validated before it is used', (tester) async {
    final h = await pumpCrop(tester);

    await tester.tap(find.textContaining('Custom'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('custom-width')), '0');
    await tester.enterText(find.byKey(const Key('custom-height')), 'abc');
    await tester.tap(find.text('OK'));
    await tester.pump();
    expect(find.text('Enter 1 to 1000 mm'), findsNWidgets(2));

    await tester.enterText(find.byKey(const Key('custom-width')), '100');
    await tester.enterText(find.byKey(const Key('custom-height')), '150.5');
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();

    expect(find.text('Custom 100 × 150.5 mm'), findsOneWidget);
    expect((await confirm(tester, h)).pageSize, CustomPageSize(100, 150.5));
  });

  testWidgets('a custom size accepts a decimal comma', (tester) async {
    final h = await pumpCrop(tester);

    await tester.tap(find.textContaining('Custom'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('custom-height')), '150,5');
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();

    expect(find.text('Enter 1 to 1000 mm'), findsNothing);
    expect((await confirm(tester, h)).pageSize.heightMm, 150.5);
  });

  testWidgets('Retake calls onRetake', (tester) async {
    final h = await pumpCrop(tester);

    await tester.tap(find.text('Retake'));

    expect(h.retakes, 1);
    expect(h.confirmed, isEmpty);
  });
}
