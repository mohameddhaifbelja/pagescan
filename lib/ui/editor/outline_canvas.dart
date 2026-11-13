import 'dart:math' as math;
import 'dart:ui' as ui;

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
  ({EditorHandle handle, Offset grab, Offset finger})? _drag;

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
    _reported = null;
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final area = constraints.biggest;
        final photo = widget.photo;
        final fit = ImageFit(
          Size(photo.width.toDouble(), photo.height.toDouble()),
          (Offset.zero & area).deflate(AppSpace.s16),
        );
        final outline = widget.outline;
        final handles = [
          for (final (h, p) in handlesOf(outline)) (h, fit.toDisplay(p)),
        ];
        final curves = {
          for (final side in Side.values)
            side: [for (final p in outline.sideCurve(side)) fit.toDisplay(p)],
        };
        final drag = _drag;
        final color = isFlattenable(outline)
            ? AppColors.outline
            : AppColors.danger;
        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          excludeFromSemantics: true,
          dragStartBehavior: DragStartBehavior.down,
          onPanStart: (d) => _start(d.localPosition, handles),
          onPanUpdate: (d) => _update(d.localPosition, fit),
          onPanEnd: (_) => _end(),
          onPanCancel: _end,
          onTapUp: (d) => _addAt(d.localPosition, handles, curves, fit),
          onDoubleTapDown: (d) => _removeAt(d.localPosition, handles),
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
                      handles: handles,
                      active: drag?.handle,
                      color: color,
                    ),
                  ),
                ),
              ),
              for (final (h, at) in handles)
                Positioned.fromRect(
                  key: ValueKey(h),
                  rect: Rect.fromCircle(center: at, radius: handleReach),
                  child: _handleSemantics(h),
                ),
              if (drag != null)
                Positioned.fromRect(
                  key: const Key('loupe'),
                  rect: Rect.fromCircle(
                    center: loupeCenter(area, drag.finger, _loupeSize),
                    radius: _loupeSize / 2,
                  ),
                  child: CustomPaint(
                    painter: _LoupePainter(
                      photo: photo,
                      photoRect: fit.rect,
                      curves: curves,
                      target: drag.finger + drag.grab,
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

  void _start(Offset touch, List<(EditorHandle, Offset)> handles) {
    final handle = nearestHandle(handles, touch);
    if (handle == null) return;
    final at = handles.firstWhere((h) => h.$1 == handle).$2;
    setState(() => _drag = (handle: handle, grab: at - touch, finger: touch));
  }

  void _update(Offset touch, ImageFit fit) {
    final drag = _drag;
    if (drag == null) return;
    final moved = dragHandle(
      _outline,
      drag.handle,
      fit.toNorm(touch + drag.grab),
    );
    setState(
      () => _drag = (handle: moved.handle, grab: drag.grab, finger: touch),
    );
    _report(moved.outline);
  }

  void _end() => setState(() => _drag = null);

  void _addAt(
    Offset touch,
    List<(EditorHandle, Offset)> handles,
    Map<Side, List<Offset>> curves,
    ImageFit fit,
  ) {
    if (nearestHandle(handles, touch) != null) return;
    final hit = sideHit(curves, touch);
    if (hit == null) return;
    final outline = _outline;
    if (outline.pointsOn(hit.side).length == PageOutline.maxSidePoints) return;
    _report(outline.addSidePoint(hit.side, fit.toNorm(hit.at)));
  }

  void _removeAt(Offset touch, List<(EditorHandle, Offset)> handles) {
    if (nearestHandle(handles, touch) case SidePointHandle(
      :final side,
      :final index,
    )) {
      _report(_outline.removeSidePoint(side, index));
    }
  }

  Widget _handleSemantics(EditorHandle handle) {
    final outline = _outline;
    final at = handlesOf(outline).firstWhere((h) => h.$1 == handle).$2;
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
class _LoupePainter extends CustomPainter {
  _LoupePainter({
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
  bool shouldRepaint(_LoupePainter old) => true;
}
