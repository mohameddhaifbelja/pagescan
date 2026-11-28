import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:pagescan/core/model/corners.dart';
import 'package:pagescan/core/model/page_outline.dart';
import 'package:pagescan/core/model/page_size.dart';
import 'package:pagescan/core/model/page_size_choice.dart';
import 'package:pagescan/ui/editor/outline_canvas.dart';
import 'package:pagescan/ui/editor/outline_editor_screen.dart';
import 'package:pagescan/ui/editor/outline_geometry.dart';
import 'package:pagescan/ui/widgets/buttons.dart';

import '../app_font.dart';

class Harness {
  final confirmed = <(PageOutline, PageSizeChoice)>[];
  int retakes = 0;
  int backs = 0;
  Completer<PageOutline?>? detection;
}

Future<String> writePng(int width, int height) async {
  final image = await createTestImage(width: width, height: height);
  final png = await image.toByteData(format: ui.ImageByteFormat.png);
  final dir = await Directory.systemTemp.createTemp('editor_test');
  addTearDown(() => dir.deleteSync(recursive: true));
  final file = File('${dir.path}/page.png');
  await file.writeAsBytes(png!.buffer.asUint8List());
  return file.path;
}

/// A landscape-stored JPEG that EXIF orientation 6 turns upright to [width] x [height].
Future<String> writeRotatedJpeg(int width, int height) async {
  final upright = img.Image(width: width, height: height);
  final stored = img.copyRotate(upright, angle: -90)
    ..exif.imageIfd.orientation = 6;
  final dir = await Directory.systemTemp.createTemp('editor_test');
  addTearDown(() => dir.deleteSync(recursive: true));
  final file = File('${dir.path}/page.jpg');
  await file.writeAsBytes(img.encodeJpg(stored));
  return file.path;
}

/// Decodes the photo into the image cache, so the screen gets it synchronously.
Future<void> precache(String path) async {
  final done = Completer<void>();
  final stream = editorPhoto(path).resolve(ImageConfiguration.empty);
  final listener = ImageStreamListener(
    (info, _) => done.complete(),
    onError: (e, _) => done.completeError(e),
  );
  stream.addListener(listener);
  await done.future;
  stream.removeListener(listener);
}

Future<Harness> pumpEditor(
  WidgetTester tester, {
  PageOutline? outline,
  bool autoDetected = true,
  Size surface = const Size(390, 844),
  double textScale = 1,
  EdgeInsets insets = EdgeInsets.zero,
  Future<String> Function()? photo,
  String pageLabel = 'Adjust page 4',
}) async {
  tester.view.physicalSize = surface;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final path = (await tester.runAsync(() async {
    final p = await (photo ?? () => writePng(300, 400))();
    await precache(p);
    return p;
  }))!;
  final h = Harness();
  await tester.pumpWidget(
    MaterialApp(
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(
          context,
        ).copyWith(textScaler: TextScaler.linear(textScale), padding: insets),
        child: child!,
      ),
      home: OutlineEditorScreen(
        photoPath: path,
        initialOutline: outline,
        initialPageSize: const AutoPageSize(),
        pageLabel: pageLabel,
        autoDetected: autoDetected,
        onConfirm: (o, s) => h.confirmed.add((o, s)),
        onRetake: () => h.retakes++,
        onBack: () => h.backs++,
        onDetectAgain: () => (h.detection = Completer()).future,
      ),
    ),
  );
  await tester.pump();
  return h;
}

Finder handle(EditorHandle h) => find.byKey(handleKey(h));

PrimaryButton flatten(WidgetTester tester) =>
    tester.widget<PrimaryButton>(find.byType(PrimaryButton));

Future<(PageOutline, PageSizeChoice)> confirm(
  WidgetTester tester,
  Harness h,
) async {
  await tester.tap(find.text('Flatten page'));
  await tester.pump(kDoubleTapTimeout);
  return h.confirmed.single;
}

Future<void> drag(WidgetTester tester, EditorHandle from, Offset by) async {
  await tester.dragFrom(tester.getCenter(handle(from)), by);
  await tester.pump(kDoubleTapTimeout);
}

void main() {
  testWidgets('starts from an inset rectangle with a manual hint', (
    tester,
  ) async {
    final h = await pumpEditor(tester, autoDetected: false);
    expect(find.text('Adjust page 4'), findsOneWidget);
    expect(find.text('Drag the corners to the page edges'), findsOneWidget);
    final (outline, size) = await confirm(tester, h);
    expect(outline, PageOutline(Corners.inset()));
    expect(size, const AutoPageSize());
  });

  testWidgets('confirms the outline shaped by real gestures', (tester) async {
    final h = await pumpEditor(
      tester,
      outline: PageOutline(Corners.inset(0.2)),
    );
    expect(find.text('Edges found for you'), findsOneWidget);
    await drag(tester, const CornerHandle(1), const Offset(30, -30));
    await drag(tester, const GhostHandle(Side.top), const Offset(0, -40));
    final bottomLeft = tester.getCenter(handle(const CornerHandle(3)));
    final bottomRight = tester.getCenter(handle(const CornerHandle(2)));
    await tester.tapAt(Offset.lerp(bottomRight, bottomLeft, 0.25)!);
    await tester.pump(kDoubleTapTimeout);
    await tester.tap(find.text('A4'));
    await tester.pump();

    final (outline, size) = await confirm(tester, h);
    expect(size, const FixedPageSize(A4()));
    expect(outline.corners.topRight.x, greaterThan(0.8));
    expect(outline.corners.topRight.y, lessThan(0.2));
    expect(outline.pointsOn(Side.top).single.y, lessThan(0.2));
    expect(outline.pointsOn(Side.bottom).single.x, closeTo(0.65, 0.01));
  });

  testWidgets('crossed corners turn Flatten off until they are dragged apart', (
    tester,
  ) async {
    final h = await pumpEditor(
      tester,
      outline: PageOutline(Corners.inset(0.2)),
    );
    final topLeft = tester.getCenter(handle(const CornerHandle(0)));
    final bottomRight = tester.getCenter(handle(const CornerHandle(2)));
    await drag(
      tester,
      const CornerHandle(0),
      bottomRight - topLeft + const Offset(20, 20),
    );
    expect(flatten(tester).onPressed, isNull);
    expect(
      find.text(
        "This shape can't be flattened. Drag the corners out to the page corners.",
      ),
      findsOneWidget,
    );
    await drag(
      tester,
      const CornerHandle(0),
      topLeft - tester.getCenter(handle(const CornerHandle(0))),
    );
    expect(flatten(tester).onPressed, isNotNull);
    await confirm(tester, h);
    expect(h.confirmed, hasLength(1));
  });

  testWidgets('Find edges again replaces the outline, or keeps it on a miss', (
    tester,
  ) async {
    final h = await pumpEditor(tester, autoDetected: false);
    Future<void> detect(PageOutline? result) async {
      await tester.tap(find.bySemanticsLabel('Find edges again'));
      await tester.pump();
      h.detection!.complete(result);
      await tester.pump();
    }

    final found = PageOutline(Corners.inset(0.3));
    await detect(found);
    expect(find.text('Edges found for you'), findsOneWidget);
    await detect(null);
    expect(
      find.text('No page found. Drag the corners yourself.'),
      findsOneWidget,
    );
    final (outline, _) = await confirm(tester, h);
    expect(outline, found);
  });

  testWidgets('a miss keeps added side handles and dragged corners', (
    tester,
  ) async {
    final h = await pumpEditor(
      tester,
      outline: PageOutline(Corners.inset(0.2)),
    );
    await drag(tester, const CornerHandle(1), const Offset(20, -20));
    for (final side in [Side.top, Side.left]) {
      final a = tester.getCenter(handle(CornerHandle(side.index)));
      final b = tester.getCenter(handle(CornerHandle((side.index + 1) % 4)));
      await tester.tapAt(Offset.lerp(a, b, 0.3)!);
      await tester.pump(kDoubleTapTimeout);
    }
    final canvas = tester.widget<OutlineCanvas>(find.byType(OutlineCanvas));
    final shaped = canvas.outline;
    expect(shaped.pointsOn(Side.top), hasLength(1));
    expect(shaped.pointsOn(Side.left), hasLength(1));
    await tester.tap(find.bySemanticsLabel('Find edges again'));
    await tester.pump();
    h.detection!.complete(null);
    await tester.pump();
    expect(
      find.text('No page found. Drag the corners yourself.'),
      findsOneWidget,
    );
    expect(
      tester.widget<OutlineCanvas>(find.byType(OutlineCanvas)).outline,
      shaped,
    );
    final found = PageOutline(Corners.inset(0.3));
    await tester.tap(find.bySemanticsLabel('Find edges again'));
    await tester.pump();
    h.detection!.complete(found);
    await tester.pump();
    final (outline, _) = await confirm(tester, h);
    expect(outline, found);
  });

  testWidgets('Retake and Back report through their callbacks', (tester) async {
    final h = await pumpEditor(tester);
    await tester.tap(find.text('Retake'));
    await tester.tap(find.bySemanticsLabel('Back'));
    await tester.pump(kDoubleTapTimeout);
    expect((h.retakes, h.backs), (1, 1));
  });

  for (final surface in [
    const Size(320, 568),
    const Size(360, 640),
    const Size(412, 915),
  ]) {
    for (final scale in [1.0, 1.15, 1.2, 1.25, 1.3, 2.0]) {
      testWidgets('shows both button labels whole on $surface at $scale', (
        tester,
      ) async {
        await loadAppFont();
        await pumpEditor(tester, surface: surface, textScale: scale);
        for (final label in ['Flatten page', 'Retake']) {
          final paragraph = tester.renderObject<RenderParagraph>(
            find.text(label),
          );
          expect(paragraph.didExceedMaxLines, isFalse, reason: label);
        }
      });
    }
  }

  for (final surface in [const Size(320, 568), const Size(360, 640)]) {
    testWidgets('shows the size chips first at double text on $surface', (
      tester,
    ) async {
      await loadAppFont();
      await pumpEditor(tester, surface: surface, textScale: 2);
      final visible = tester.getRect(find.byType(SingleChildScrollView));
      final chip = tester.getRect(find.text('Auto'));
      expect(visible.top, lessThanOrEqualTo(chip.top));
      expect(visible.bottom, greaterThanOrEqualTo(chip.bottom));
    });
  }

  for (final surface in [const Size(640, 360), const Size(360, 320)]) {
    testWidgets('keeps the size chips in a short $surface window', (
      tester,
    ) async {
      await loadAppFont();
      await pumpEditor(tester, surface: surface, textScale: 1.3);
      expect(tester.takeException(), isNull);
      final visible = tester.getRect(find.byType(SingleChildScrollView));
      final chip = tester.getRect(find.text('Auto'));
      expect(visible.top, lessThanOrEqualTo(chip.top));
      expect(visible.bottom, greaterThanOrEqualTo(chip.bottom));
    });
  }

  for (final width in phoneWidths) {
    testWidgets('nothing is cut and the photo stays usable at $width wide', (
      tester,
    ) async {
      await loadAppFont();
      final small = <String>[];
      for (final height in [568.0, 640.0]) {
        for (final bars in const [
          EdgeInsets.zero,
          EdgeInsets.only(top: 24, bottom: 48),
          EdgeInsets.only(top: 48, bottom: 48),
        ]) {
          for (final scale in fineTextScales) {
            for (final auto in [true, false]) {
              await tester.pumpWidget(const SizedBox());
              await pumpEditor(
                tester,
                surface: Size(width, height),
                textScale: scale,
                insets: bars,
                autoDetected: auto,
                pageLabel: 'Adjust page 12',
              );
              await expectNothingCut(tester);
              final canvas = tester.getSize(find.byType(OutlineCanvas)).height;
              if (canvas < 120) small.add('$height $bars x$scale: $canvas');
              if (canvas < 200) {
                final caption = auto
                    ? 'Edges found for you'
                    : 'Drag the corners to the page edges';
                expect(find.text(caption), findsNothing);
              }
              final viewport = tester.getRect(
                find.byType(SingleChildScrollView),
              );
              final chip = tester.getRect(find.text('Auto'));
              expect(viewport.top, lessThanOrEqualTo(chip.top));
              expect(viewport.bottom, greaterThanOrEqualTo(chip.bottom));
            }
          }
        }
      }
      expect(small, isEmpty, reason: '${small.length} under 120 px');
    });
  }

  testWidgets('fits a small phone at double text size', (tester) async {
    await loadAppFont();
    await pumpEditor(
      tester,
      surface: const Size(360, 640),
      textScale: 2,
      insets: const EdgeInsets.only(top: 24, bottom: 48),
    );
    expect(
      tester.getSize(find.byType(OutlineCanvas)).height,
      greaterThanOrEqualTo(200),
    );
    final screen = Offset.zero & const Size(360, 640);
    final button = tester.getRect(find.byType(PrimaryButton));
    expect(screen.contains(button.topLeft), isTrue);
    expect(screen.contains(button.bottomRight - const Offset(1, 1)), isTrue);
  });

  testWidgets('a detection that ends after an edit leaves the edit alone', (
    tester,
  ) async {
    final h = await pumpEditor(
      tester,
      outline: PageOutline(Corners.inset(0.2)),
    );
    await tester.tap(find.bySemanticsLabel('Find edges again'));
    await tester.pump();
    expect(find.bySemanticsLabel('Finding edges'), findsOneWidget);
    await drag(tester, const CornerHandle(1), const Offset(30, -30));
    h.detection!.complete(PageOutline(Corners.inset(0.3)));
    await tester.pump();
    expect(find.text('Kept your changes.'), findsOneWidget);
    expect(find.bySemanticsLabel('Find edges again'), findsOneWidget);
    final (outline, _) = await confirm(tester, h);
    expect(outline.corners.topRight.x, greaterThan(0.8));
  });

  testWidgets('decodes a large EXIF-rotated photo upright and scaled down', (
    tester,
  ) async {
    await pumpEditor(tester, photo: () => writeRotatedJpeg(1600, 2400));
    final canvas = tester.widget<OutlineCanvas>(find.byType(OutlineCanvas));
    expect((canvas.photo.width, canvas.photo.height), (1365, 2048));
    final fit = ImageFit(
      const Size(1365, 2048),
      tester.getRect(find.byType(OutlineCanvas)).deflate(16),
    );
    expect(
      tester.getCenter(handle(const CornerHandle(2))),
      fit.toDisplay(Corners.inset().bottomRight),
    );
  });
}
