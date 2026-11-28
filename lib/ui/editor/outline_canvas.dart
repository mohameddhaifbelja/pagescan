import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:clock/clock.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';

import '../../core/model/norm_point.dart';
import '../../core/model/page_outline.dart';
import '../theme/tokens.dart';
import 'outline_geometry.dart';

const double _loupeSize = 112;
const double _loupeScale = 2;
const double _nudge = 0.01;

const _moves = [
  (CustomSemanticsAction(label: 'Move up'), Offset(0, -_nudge)),
  (CustomSemanticsAction(label: 'Move down'), Offset(0, _nudge)),
  (CustomSemanticsAction(label: 'Move left'), Offset(-_nudge, 0)),
  (CustomSemanticsAction(label: 'Move right'), Offset(_nudge, 0)),
];
const _remove = CustomSemanticsAction(label: 'Remove handle');
const _cornerNames = ['Top left', 'Top right', 'Bottom right', 'Bottom left'];

/// The key of [handle]'s semantics node; a ghost shares its key with the side point it becomes, so focus survives the change.
Key handleKey(EditorHandle handle) => ValueKey(switch (handle) {
  GhostHandle(:final side) => SidePointHandle(side, 0),
  _ => handle,
});

/// The photo with an editable page outline: drag corners and side handles, tap a side to add a handle, double-tap one to remove it.
class OutlineCanvas extends StatefulWidget {
  const OutlineCanvas({
    super.key,
    required this.photo,
    required this.outline,
    required this.onChanged,
  });

  final ui.Image photo;
  final PageOutline outline;
  final ValueChanged<PageOutline> onChanged;

  @override
  State<OutlineCanvas> createState() => _OutlineCanvasState();
}

class _OutlineCanvasState extends State<OutlineCanvas> {
  /// The held handle and where the finger has carried it, unclamped, in display space.
  ({EditorHandle handle, Offset at})? _drag;

  /// The handle last tapped and how long ago, to spot a double tap.
  ({EditorHandle handle, Stopwatch since})? _lastTap;

  /// The last outline reported, so pointer events landing before the parent rebuilds build on it.
  PageOutline? _reported;

  PageOutline get _outline => _reported ?? widget.outline;

  void _report(PageOutline outline) {
    _reported = outline;
    widget.onChanged(outline);
  }

  @override
  void didUpdateWidget(OutlineCanvas old) {
    super.didUpdateWidget(old);
    if (widget.outline != (_reported ?? old.outline)) {
      _drag = null;
      _lastTap = null;
    }
    _reported = null;
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final photo = widget.photo;
        final fit = ImageFit(
          Size(photo.width.toDouble(), photo.height.toDouble()),
          (Offset.zero & constraints.biggest).deflate(AppSpace.s16),
        );
        if (fit.rect.isEmpty) return const SizedBox.expand();
        final outline = widget.outline;
        final handles = handlesOf(outline);
        final curves = {
          for (final side in Side.values)
            side: [for (final p in outline.sideCurve(side)) fit.toDisplay(p)],
        };
        final color = outline.isValid ? AppColors.outline : AppColors.danger;
        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          excludeFromSemantics: true,
          dragStartBehavior: DragStartBehavior.down,
          onPanStart: (d) => _start(d.localPosition, fit),
          onPanUpdate: (d) => _update(d.delta, fit),
          onPanEnd: (_) => _end(),
          onPanCancel: _end,
          onTapUp: (d) => _tap(d.localPosition, fit),
          child: Stack(
            children: [
              Positioned.fill(
                child: Semantics(
                  label: 'Photo with the page outline',
                  child: CustomPaint(
                    painter: _OutlinePainter(
                      photo: photo,
                      photoRect: fit.rect,
                      curves: curves,
                      handles: [
                        for (final (h, p) in handles) (h, fit.toDisplay(p)),
                      ],
                      active: _drag?.handle,
                      color: color,
                    ),
                  ),
                ),
              ),
              for (final (h, p) in handles)
                Positioned.fromRect(
                  key: handleKey(h),
                  rect: Rect.fromCircle(
                    center: fit.toDisplay(p),
                    radius: handleReach,
                  ),
                  child: _handleSemantics(outline, h, p),
                ),
              if (_drag case final drag?)
                Positioned.fromRect(
                  key: const Key('loupe'),
                  rect: Rect.fromCircle(
                    center: loupeCenter(
                      constraints.biggest,
                      drag.at,
                      _loupeSize,
                    ),
                    radius: _loupeSize / 2,
                  ),
                  child: CustomPaint(
                    painter: LoupePainter(
                      photo: photo,
                      photoRect: fit.rect,
                      curves: curves,
                      target: fit.toDisplay(
                        handles
                            .firstWhere(
                              (h) => h.$1 == drag.handle,
                              orElse: () => (drag.handle, fit.toNorm(drag.at)),
                            )
                            .$2,
                      ),
                      color: color,
                    ),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }

  /// The handles of the outline being edited, in display space.
  List<(EditorHandle, Offset)> _displayHandles(ImageFit fit) => [
    for (final (h, p) in handlesOf(_outline)) (h, fit.toDisplay(p)),
  ];

  void _start(Offset touch, ImageFit fit) {
    _lastTap = null;
    final handles = _displayHandles(fit);
    final handle = nearestHandle(handles, touch);
    if (handle == null) return;
    final at = handles.firstWhere((h) => h.$1 == handle).$2;
    setState(() => _drag = (handle: handle, at: at));
  }

  void _update(Offset delta, ImageFit fit) {
    final drag = _drag;
    if (drag == null) return;
    final at = drag.at + delta;
    final moved = dragHandle(_outline, drag.handle, fit.toNorm(at));
    setState(() => _drag = (handle: moved.handle, at: at));
    _report(moved.outline);
  }

  void _end() => setState(() => _drag = null);

  /// A tap on a handle arms a double tap that removes a side handle; a tap on a side adds one there.
  void _tap(Offset touch, ImageFit fit) {
    final last = _lastTap;
    _lastTap = null;
    final handle = nearestHandle(_displayHandles(fit), touch);
    if (handle != null) {
      if (handle case SidePointHandle(:final side, :final index)
          when last?.handle == handle &&
              last!.since.elapsed < kDoubleTapTimeout) {
        _report(_outline.removeSidePoint(side, index));
      } else {
        _lastTap = (handle: handle, since: clock.stopwatch()..start());
      }
      return;
    }
    final outline = _outline;
    final hit = sideHit({
      for (final side in Side.values)
        side: [for (final p in outline.sideCurve(side)) fit.toDisplay(p)],
    }, touch);
    if (hit == null) return;
    if (outline.pointsOn(hit.side).length == PageOutline.maxSidePoints) return;
    _report(outline.addSidePoint(hit.side, fit.toNorm(hit.at)));
  }

  Widget _handleSemantics(
    PageOutline outline,
    EditorHandle handle,
    NormPoint at,
  ) {
    void move(Offset by) => _report(
      dragHandle(
        outline,
        handle,
        NormPoint(
          (at.x + by.dx).clamp(0.0, 1.0),
          (at.y + by.dy).clamp(0.0, 1.0),
        ),
      ).outline,
    );
    return Semantics(
      container: true,
      label: switch (handle) {
        CornerHandle(:final index) => '${_cornerNames[index]} corner',
        SidePointHandle(:final side, :final index) =>
          '${_sideName(side)} side handle ${index + 1}',
        GhostHandle(:final side) => '${_sideName(side)} side middle',
      },
      value: '${(at.x * 100).round()}% across, ${(at.y * 100).round()}% down',
      customSemanticsActions: {
        for (final (action, by) in _moves) action: () => move(by),
        if (handle case SidePointHandle(:final side, :final index))
          _remove: () => _report(outline.removeSidePoint(side, index)),
      },
      child: const SizedBox.expand(),
    );
  }
}

String _sideName(Side side) =>
    side.name[0].toUpperCase() + side.name.substring(1);

Path _outlinePath(Map<Side, List<Offset>> curves) => Path()
  ..addPolygon([
    for (final side in Side.values) ...curves[side]!.skip(1),
  ], true);

void _drawPhoto(Canvas canvas, ui.Image photo, Rect rect) =>
    canvas.drawImageRect(
      photo,
      Offset.zero & Size(photo.width.toDouble(), photo.height.toDouble()),
      rect,
      Paint()..filterQuality = FilterQuality.medium,
    );

class _OutlinePainter extends CustomPainter {
  _OutlinePainter({
    required this.photo,
    required this.photoRect,
    required this.curves,
    required this.handles,
    required this.active,
    required this.color,
  });

  final ui.Image photo;
  final Rect photoRect;
  final Map<Side, List<Offset>> curves;
  final List<(EditorHandle, Offset)> handles;
  final EditorHandle? active;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    _drawPhoto(canvas, photo, photoRect);
    final path = _outlinePath(curves);
    canvas.drawPath(path, Paint()..color = color.withValues(alpha: 0.12));
    canvas.drawPath(
      path,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 4
        ..strokeJoin = StrokeJoin.round,
    );
    for (final (h, at) in handles) {
      if (h == active) {
        _drawActive(canvas, at);
      } else if (h is CornerHandle) {
        _drawRing(
          canvas,
          at,
          10,
          fill: AppColors.onDark,
          stroke: color,
          width: 4,
        );
      } else {
        _drawDiamond(canvas, at);
      }
    }
  }

  void _drawActive(Canvas canvas, Offset at) {
    canvas.drawCircle(at, 24, Paint()..color = color.withValues(alpha: 0.32));
    _drawRing(canvas, at, 12, fill: color, stroke: AppColors.onDark, width: 4);
  }

  void _drawRing(
    Canvas canvas,
    Offset at,
    double radius, {
    required Color fill,
    required Color stroke,
    required double width,
  }) {
    canvas.drawCircle(at, radius, Paint()..color = fill);
    canvas.drawCircle(
      at,
      radius,
      Paint()
        ..color = stroke
        ..style = PaintingStyle.stroke
        ..strokeWidth = width,
    );
  }

  void _drawDiamond(Canvas canvas, Offset at) {
    final diamond = RRect.fromRectAndRadius(
      Rect.fromCenter(center: Offset.zero, width: 16, height: 16),
      const Radius.circular(4),
    );
    canvas
      ..save()
      ..translate(at.dx, at.dy)
      ..rotate(math.pi / 4)
      ..drawRRect(diamond, Paint()..color = color)
      ..drawRRect(
        diamond,
        Paint()
          ..color = AppColors.onDark
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3,
      )
      ..restore();
  }

  @override
  bool shouldRepaint(_OutlinePainter old) => true;
}

/// The photo around [target], enlarged, with the outline and a crosshair.
class LoupePainter extends CustomPainter {
  LoupePainter({
    required this.photo,
    required this.photoRect,
    required this.curves,
    required this.target,
    required this.color,
  });

  final ui.Image photo;
  final Rect photoRect;
  final Map<Side, List<Offset>> curves;
  final Offset target;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final radius = size.shortestSide / 2;
    canvas
      ..save()
      ..clipPath(
        Path()..addOval(Rect.fromCircle(center: center, radius: radius)),
      )
      ..drawColor(AppColors.darkGround, BlendMode.src)
      ..translate(center.dx, center.dy)
      ..scale(_loupeScale)
      ..translate(-target.dx, -target.dy);
    _drawPhoto(canvas, photo, photoRect);
    canvas
      ..drawPath(
        _outlinePath(curves),
        Paint()
          ..color = color
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3
          ..strokeJoin = StrokeJoin.round,
      )
      ..restore();
    final white = Paint()
      ..color = AppColors.onDark
      ..strokeWidth = 2
      ..strokeCap = StrokeCap.round;
    canvas
      ..drawLine(center.translate(0, -16), center.translate(0, 16), white)
      ..drawLine(center.translate(-16, 0), center.translate(16, 0), white)
      ..drawCircle(
        center,
        radius - 2,
        white
          ..style = PaintingStyle.stroke
          ..strokeWidth = 4,
      );
  }

  @override
  bool shouldRepaint(LoupePainter old) => true;
}
