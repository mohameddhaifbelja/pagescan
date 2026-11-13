import 'dart:ui' as ui;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pagescan/core/model/corners.dart';
import 'package:pagescan/core/model/norm_point.dart';
import 'package:pagescan/core/model/page_outline.dart';
import 'package:pagescan/ui/editor/outline_canvas.dart';
import 'package:pagescan/ui/editor/outline_geometry.dart';

const canvasSize = Size(300, 400);

/// Keeps the outline the canvas reports, as a screen would.
class _Host extends StatefulWidget {
  const _Host(this.photo, this.initial);

  final ui.Image photo;
  final PageOutline initial;

  @override
  State<_Host> createState() => _HostState();
}

class _HostState extends State<_Host> {
  late PageOutline outline = widget.initial;

  @override
  Widget build(BuildContext context) => MaterialApp(
    home: Center(
      child: SizedBox.fromSize(
        size: canvasSize,
        child: OutlineCanvas(
          photo: widget.photo,
          outline: outline,
          onChanged: (o) => setState(() => outline = o),
        ),
      ),
    ),
  );
}

Future<void> pumpCanvas(
  WidgetTester tester, {
  required int width,
  required int height,
  PageOutline? outline,
}) async {
  final photo = (await tester.runAsync(
    () => createTestImage(width: width, height: height),
  ))!;
  await tester.pumpWidget(
    _Host(photo, outline ?? PageOutline(Corners.inset(0.2))),
  );
}

PageOutline outlineOf(WidgetTester tester) =>
    tester.state<_HostState>(find.byType(_Host)).outline;

/// The fit the canvas must use: the photo contained in the canvas minus a 16 px inset.
ImageFit fitOf(WidgetTester tester, int width, int height) => ImageFit(
  Size(width.toDouble(), height.toDouble()),
  tester.getRect(find.byType(OutlineCanvas)).deflate(16),
);

Finder handle(EditorHandle h) => find.byKey(ValueKey(h));

void expectNear(NormPoint actual, NormPoint expected) {
  expect(actual.x, closeTo(expected.x, 0.01));
  expect(actual.y, closeTo(expected.y, 0.01));
}

void main() {
  for (final (name, w, h) in [
    ('portrait', 200, 400),
    ('landscape', 400, 200),
  ]) {
    testWidgets('places handles on a letterboxed $name photo', (tester) async {
      await pumpCanvas(tester, width: w, height: h);
      final fit = fitOf(tester, w, h);
      expect(
        tester.getCenter(handle(const CornerHandle(2))),
        fit.toDisplay(const NormPoint(0.8, 0.8)),
      );
      expect(
        tester.getCenter(handle(const GhostHandle(Side.left))),
        fit.toDisplay(const NormPoint(0.2, 0.5)),
      );
    });
  }

  testWidgets('dragging a corner moves it', (tester) async {
    await pumpCanvas(tester, width: 400, height: 200);
    final fit = fitOf(tester, 400, 200);
    final from = tester.getCenter(handle(const CornerHandle(0)));
    await tester.dragFrom(from, const Offset(-20, -10));
    await tester.pump(kDoubleTapTimeout);
    expectNear(
      outlineOf(tester).corners.topLeft,
      fit.toNorm(from + const Offset(-20, -10)),
    );
  });

  testWidgets('dragging a ghost midpoint bends that side', (tester) async {
    await pumpCanvas(tester, width: 200, height: 400);
    final fit = fitOf(tester, 200, 400);
    final from = tester.getCenter(handle(const GhostHandle(Side.top)));
    await tester.dragFrom(from, const Offset(0, -30));
    await tester.pump(kDoubleTapTimeout);
    final points = outlineOf(tester).pointsOn(Side.top);
    expect(points, hasLength(1));
    expectNear(points.single, fit.toNorm(from + const Offset(0, -30)));
    expect(handle(const GhostHandle(Side.top)), findsNothing);
    expect(handle(const SidePointHandle(Side.top, 0)), findsOneWidget);
  });

  testWidgets('a touch between two close handles drags the nearer one', (
    tester,
  ) async {
    final tight = PageOutline(
      Corners.inset(0.2),
      top: const [NormPoint(0.22, 0.2)],
    );
    await pumpCanvas(tester, width: 400, height: 400, outline: tight);
    final corner = tester.getCenter(handle(const CornerHandle(0)));
    final point = tester.getCenter(handle(const SidePointHandle(Side.top, 0)));
    expect((point - corner).distance, lessThan(48));
    await tester.dragFrom(point + const Offset(1, 0), const Offset(0, 30));
    await tester.pump(kDoubleTapTimeout);
    expect(outlineOf(tester).corners.topLeft, const NormPoint(0.2, 0.2));
    expect(outlineOf(tester).pointsOn(Side.top).single.y, greaterThan(0.25));
  });

  testWidgets('tapping a side adds a handle there, up to three', (
    tester,
  ) async {
    await pumpCanvas(tester, width: 400, height: 400);
    final fit = fitOf(tester, 400, 400);
    for (final x in [0.3, 0.45, 0.6, 0.7]) {
      await tester.tapAt(fit.toDisplay(NormPoint(x, 0.8)));
      await tester.pump(kDoubleTapTimeout);
    }
    final points = outlineOf(tester).pointsOn(Side.bottom);
    expect(points, hasLength(3));
    for (final p in points) {
      expect(p.y, closeTo(0.8, 0.005));
    }
    expect(
      [for (final p in points) p.x],
      [closeTo(0.6, 0.005), closeTo(0.45, 0.005), closeTo(0.3, 0.005)],
    );
  });

  testWidgets('double-tapping a side handle removes it', (tester) async {
    await pumpCanvas(
      tester,
      width: 400,
      height: 400,
      outline: PageOutline(
        Corners.inset(0.2),
        right: const [NormPoint(0.85, 0.4), NormPoint(0.85, 0.6)],
      ),
    );
    final at = tester.getCenter(handle(const SidePointHandle(Side.right, 0)));
    await tester.tapAt(at);
    await tester.pump(const Duration(milliseconds: 50));
    await tester.tapAt(at);
    await tester.pump(kDoubleTapTimeout);
    expect(outlineOf(tester).pointsOn(Side.right), [
      const NormPoint(0.85, 0.6),
    ]);
  });

  testWidgets('shows a magnifier only while a handle is dragged', (
    tester,
  ) async {
    await pumpCanvas(tester, width: 400, height: 400);
    final loupe = find.byKey(const Key('loupe'));
    final from = tester.getCenter(handle(const CornerHandle(0)));
    final gesture = await tester.startGesture(from);
    await gesture.moveBy(const Offset(20, 20));
    await tester.pump();
    expect(loupe, findsOneWidget);
    final finger = from + const Offset(20, 20);
    expect(tester.getRect(loupe).contains(finger), isFalse);
    await gesture.up();
    await tester.pump(kDoubleTapTimeout);
    expect(loupe, findsNothing);
  });

  testWidgets('screen readers can nudge a corner and remove a side handle', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    await pumpCanvas(
      tester,
      width: 400,
      height: 400,
      outline: PageOutline(
        Corners.inset(0.2),
        left: const [NormPoint(0.1, 0.5)],
      ),
    );
    expect(
      tester.getSemantics(handle(const CornerHandle(1))),
      matchesSemantics(
        label: 'Top right corner',
        customActions: const [
          CustomSemanticsAction(label: 'Move up'),
          CustomSemanticsAction(label: 'Move down'),
          CustomSemanticsAction(label: 'Move left'),
          CustomSemanticsAction(label: 'Move right'),
        ],
      ),
    );
    Future<void> act(EditorHandle h, String label) async {
      final node = tester.getSemantics(handle(h));
      node.owner!.performAction(
        node.id,
        SemanticsAction.customAction,
        CustomSemanticsAction.getIdentifier(
          CustomSemanticsAction(label: label),
        ),
      );
      await tester.pump();
    }

    await act(const CornerHandle(1), 'Move right');
    expectNear(outlineOf(tester).corners.topRight, const NormPoint(0.81, 0.2));
    await act(const SidePointHandle(Side.left, 0), 'Remove handle');
    expect(outlineOf(tester).pointsOn(Side.left), isEmpty);
    semantics.dispose();
  });
}
