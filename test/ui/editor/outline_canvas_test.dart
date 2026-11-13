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
import 'package:pagescan/ui/theme/tokens.dart';

const canvasSize = Size(300, 400);

/// Keeps the outline the canvas reports, as a screen would.
class _Host extends StatefulWidget {
  const _Host(this.photo, this.initial, {this.accepts = true});

  final ui.Image photo;
  final PageOutline initial;

  /// False makes the host ignore every change, as a parent rejecting edits would.
  final bool accepts;

  @override
  State<_Host> createState() => _HostState();
}

class _HostState extends State<_Host> {
  late PageOutline outline = widget.initial;

  void replace(PageOutline o) => setState(() => outline = o);

  @override
  Widget build(BuildContext context) => MaterialApp(
    home: Center(
      child: SizedBox.fromSize(
        size: canvasSize,
        child: OutlineCanvas(
          photo: widget.photo,
          outline: outline,
          onChanged: (o) {
            if (widget.accepts) setState(() => outline = o);
          },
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
  bool accepts = true,
}) async {
  final photo = (await tester.runAsync(
    () => createTestImage(width: width, height: height),
  ))!;
  await tester.pumpWidget(
    _Host(photo, outline ?? PageOutline(Corners.inset(0.2)), accepts: accepts),
  );
}

PageOutline outlineOf(WidgetTester tester) =>
    tester.state<_HostState>(find.byType(_Host)).outline;

void replaceOutline(WidgetTester tester, PageOutline outline) {
  tester.state<_HostState>(find.byType(_Host)).replace(outline);
}

/// The fit the canvas must use: the photo contained in the canvas minus a 16 px inset.
ImageFit fitOf(WidgetTester tester, int width, int height) => ImageFit(
  Size(width.toDouble(), height.toDouble()),
  tester.getRect(find.byType(OutlineCanvas)).deflate(16),
);

Finder handle(EditorHandle h) => find.byKey(handleKey(h));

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

  for (final (name, outline, color) in [
    ('valid', PageOutline(Corners.inset(0.2)), AppColors.outline),
    (
      'invalid',
      PageOutline(Corners.inset(0.2)).moveCorner(0, const NormPoint(0.9, 0.9)),
      AppColors.danger,
    ),
  ]) {
    testWidgets('draws a $name outline in its colour', (tester) async {
      await pumpCanvas(tester, width: 400, height: 400, outline: outline);
      final painted = find.descendant(
        of: find.byType(OutlineCanvas),
        matching: find.byType(CustomPaint),
      );
      expect(
        tester.renderObject(painted.first),
        paints
          ..path(color: color.withValues(alpha: 0.12))
          ..path(color: color, style: PaintingStyle.stroke),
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
      await tester.pump();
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

  testWidgets(
    'the magnifier centres on the handle, not a finger past the photo',
    (tester) async {
      await pumpCanvas(tester, width: 400, height: 400);
      final fit = fitOf(tester, 400, 400);
      final from = tester.getCenter(handle(const CornerHandle(0)));
      final past = Offset(fit.rect.left - 30, from.dy) - from;
      final gesture = await tester.startGesture(from);
      await gesture.moveBy(past);
      await tester.pump();
      final target =
          tester
                  .widget<CustomPaint>(
                    find.descendant(
                      of: find.byKey(const Key('loupe')),
                      matching: find.byType(CustomPaint),
                    ),
                  )
                  .painter
              as LoupePainter;
      final local = ImageFit(
        const Size(400, 400),
        (Offset.zero & canvasSize).deflate(16),
      );
      expect(target.target, local.toDisplay(outlineOf(tester).corners.topLeft));
      expect(target.target.dx, local.rect.left);
      await gesture.up();
      await tester.pump();
    },
  );

  testWidgets('a tapped side handle can be dragged straight away', (
    tester,
  ) async {
    await pumpCanvas(
      tester,
      width: 400,
      height: 400,
      outline: PageOutline(
        Corners.inset(0.2),
        right: const [NormPoint(0.85, 0.5)],
      ),
    );
    final at = tester.getCenter(handle(const SidePointHandle(Side.right, 0)));
    await tester.tapAt(at);
    await tester.pump(const Duration(milliseconds: 50));
    await tester.dragFrom(at, const Offset(30, 0));
    await tester.pump();
    final points = outlineOf(tester).pointsOn(Side.right);
    expect(points, hasLength(1));
    expect(points.single.x, greaterThan(0.85));
  });

  testWidgets('two taps further apart than the double-tap window keep it', (
    tester,
  ) async {
    await pumpCanvas(
      tester,
      width: 400,
      height: 400,
      outline: PageOutline(
        Corners.inset(0.2),
        right: const [NormPoint(0.85, 0.5)],
      ),
    );
    final at = tester.getCenter(handle(const SidePointHandle(Side.right, 0)));
    await tester.tapAt(at);
    await tester.pump(const Duration(milliseconds: 350));
    await tester.tapAt(at);
    await tester.pump();
    expect(outlineOf(tester).pointsOn(Side.right), hasLength(1));
  });

  testWidgets('a quick tap after dragging a tapped handle keeps it', (
    tester,
  ) async {
    await pumpCanvas(
      tester,
      width: 400,
      height: 400,
      outline: PageOutline(
        Corners.inset(0.2),
        right: const [NormPoint(0.85, 0.5)],
      ),
    );
    final at = tester.getCenter(handle(const SidePointHandle(Side.right, 0)));
    await tester.tapAt(at);
    await tester.pump(const Duration(milliseconds: 20));
    await tester.dragFrom(at, const Offset(0, 40));
    await tester.pump(const Duration(milliseconds: 20));
    await tester.tapAt(
      tester.getCenter(handle(const SidePointHandle(Side.right, 0))),
    );
    await tester.pump();
    expect(outlineOf(tester).pointsOn(Side.right), hasLength(1));
  });

  testWidgets(
    'a drag started before the parent rebuilds grabs the moved handle',
    (tester) async {
      await pumpCanvas(tester, width: 400, height: 400);
      final from = tester.getCenter(handle(const GhostHandle(Side.top)));
      final first = await tester.startGesture(from);
      await first.moveBy(const Offset(0, 40));
      await first.up();
      final second = await tester.startGesture(from + const Offset(0, 40));
      await second.moveBy(const Offset(0, 40));
      await second.up();
      await tester.pump();
      final points = outlineOf(tester).pointsOn(Side.top);
      expect(points, hasLength(1));
      final fit = fitOf(tester, 400, 400);
      expect(
        points.single.y,
        greaterThan(fit.toNorm(from + const Offset(0, 60)).y),
      );
    },
  );

  testWidgets('a second finger moves the held handle by its own motion only', (
    tester,
  ) async {
    await pumpCanvas(tester, width: 400, height: 400);
    final from = tester.getCenter(handle(const CornerHandle(0)));
    final first = await tester.startGesture(from);
    await first.moveBy(const Offset(40, 0));
    await tester.pump();
    final held = tester.getCenter(handle(const CornerHandle(0)));
    final second = await tester.startGesture(from + const Offset(0, 150));
    await second.moveBy(const Offset(10, 0));
    await tester.pump();
    final after = tester.getCenter(handle(const CornerHandle(0)));
    expect((after - held).distance, lessThanOrEqualTo(10.5));
    await first.up();
    await second.up();
    await tester.pump();
  });

  testWidgets('an outline replaced mid-drag ends the drag', (tester) async {
    await pumpCanvas(
      tester,
      width: 400,
      height: 400,
      outline: PageOutline(
        Corners.inset(0.2),
        top: const [NormPoint(0.5, 0.15)],
      ),
    );
    final from = tester.getCenter(handle(const SidePointHandle(Side.top, 0)));
    final gesture = await tester.startGesture(from);
    await gesture.moveBy(const Offset(0, -40));
    await tester.pump();
    final replaced = PageOutline(Corners.inset(0.3));
    replaceOutline(tester, replaced);
    await tester.pump();
    await gesture.moveBy(const Offset(0, -10));
    await tester.pump();
    await gesture.up();
    await tester.pump();
    expect(outlineOf(tester), replaced);
  });

  testWidgets('a parent that rejects edits leaves the canvas standing', (
    tester,
  ) async {
    await pumpCanvas(tester, width: 400, height: 400, accepts: false);
    final from = tester.getCenter(handle(const GhostHandle(Side.top)));
    final gesture = await tester.startGesture(from);
    await gesture.moveBy(const Offset(0, -40));
    await tester.pump();
    await gesture.up();
    await tester.pump();
    expect(outlineOf(tester), PageOutline(Corners.inset(0.2)));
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
        value: '80% across, 20% down',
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
    expect(
      tester.getSemantics(handle(const CornerHandle(1))).value,
      '81% across, 20% down',
    );
    await act(const SidePointHandle(Side.left, 0), 'Remove handle');
    expect(outlineOf(tester).pointsOn(Side.left), isEmpty);
    final ghost = tester.getSemantics(handle(const GhostHandle(Side.top))).id;
    await act(const GhostHandle(Side.top), 'Move up');
    expect(outlineOf(tester).pointsOn(Side.top), hasLength(1));
    expect(
      tester.getSemantics(handle(const SidePointHandle(Side.top, 0))).id,
      ghost,
    );
    semantics.dispose();
  });
}
