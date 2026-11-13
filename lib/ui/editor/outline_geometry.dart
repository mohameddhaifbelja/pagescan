import 'dart:math' as math;

import 'package:flutter/painting.dart';

import '../../core/model/norm_point.dart';
import '../../core/model/page_outline.dart';
import '../theme/tokens.dart';

/// Half of the 48 px minimum touch target around every handle.
const double handleReach = 24;

/// Maps normalised image points to display offsets for a photo contained and centred in a box.
class ImageFit {
  ImageFit(Size image, Rect box)
    : rect = box.isEmpty
          ? Rect.fromCenter(center: box.center, width: 0, height: 0)
          : Alignment.center.inscribe(
              image *
                  math.min(box.width / image.width, box.height / image.height),
              box,
            );

  final Rect rect;

  Offset toDisplay(NormPoint p) =>
      Offset(rect.left + p.x * rect.width, rect.top + p.y * rect.height);

  /// The normalised point under [o], clamped to the photo; the origin when the photo has no area.
  NormPoint toNorm(Offset o) => rect.isEmpty
      ? const NormPoint(0, 0)
      : NormPoint(
          ((o.dx - rect.left) / rect.width).clamp(0.0, 1.0),
          ((o.dy - rect.top) / rect.height).clamp(0.0, 1.0),
        );
}

/// Something the user can grab on the outline.
sealed class EditorHandle {
  const EditorHandle();
}

final class CornerHandle extends EditorHandle {
  const CornerHandle(this.index);

  final int index;

  @override
  bool operator ==(Object other) =>
      other is CornerHandle && other.index == index;

  @override
  int get hashCode => index.hashCode;
}

final class SidePointHandle extends EditorHandle {
  const SidePointHandle(this.side, this.index);

  final Side side;
  final int index;

  @override
  bool operator ==(Object other) =>
      other is SidePointHandle && other.side == side && other.index == index;

  @override
  int get hashCode => Object.hash(side, index);
}

/// The midpoint of a straight side; dragging it creates the side's first point.
final class GhostHandle extends EditorHandle {
  const GhostHandle(this.side);

  final Side side;

  @override
  bool operator ==(Object other) => other is GhostHandle && other.side == side;

  @override
  int get hashCode => side.hashCode;
}

/// Every handle with its position: corners, then each side's points or its ghost.
List<(EditorHandle, NormPoint)> handlesOf(PageOutline outline) => [
  for (final (i, p) in outline.corners.asList.indexed) (CornerHandle(i), p),
  for (final side in Side.values)
    if (outline.pointsOn(side).isEmpty)
      (GhostHandle(side), outline.sideCurve(side, samplesPerSpan: 2)[1])
    else
      for (final (i, p) in outline.pointsOn(side).indexed)
        (SidePointHandle(side, i), p),
];

/// Moves [handle] to [p]; a ghost becomes the side point it created.
({PageOutline outline, EditorHandle handle}) dragHandle(
  PageOutline outline,
  EditorHandle handle,
  NormPoint p,
) => switch (handle) {
  CornerHandle(:final index) => (
    outline: outline.moveCorner(index, p),
    handle: handle,
  ),
  SidePointHandle(:final side, :final index) => (
    outline: _keepOrder(outline, outline.moveSidePoint(side, index, p), side),
    handle: handle,
  ),
  GhostHandle(:final side) => _promoteGhost(outline, side, p),
};

({PageOutline outline, EditorHandle handle}) _promoteGhost(
  PageOutline outline,
  Side side,
  NormPoint p,
) {
  final added = outline.addSidePoint(side, p);
  return _inOrder(added, side)
      ? (outline: added, handle: SidePointHandle(side, 0))
      : (outline: outline, handle: GhostHandle(side));
}

/// True when the outline is valid and every side's points run in order along it, inside the page, so it can be flattened.
// shortcut: the order check duplicates PageOutline.isValid once fix/v2-model-r1 lands; delete it then.
bool isFlattenable(PageOutline outline) =>
    outline.isValid && Side.values.every((s) => _inOrder(outline, s));

/// Refuses only a move that breaks an order that held before, so a side a corner drag stranded stays editable.
PageOutline _keepOrder(PageOutline before, PageOutline after, Side side) =>
    _inOrder(after, side) || !_inOrder(before, side) ? after : before;

bool _inOrder(PageOutline outline, Side side) {
  final c = outline.corners.asList;
  NormPoint corner(int i) => c[(side.index + i) % 4];
  final (a, b) = (corner(0), corner(1));
  final (oppositeStart, oppositeEnd) = (corner(2), corner(3));
  double along(NormPoint p) =>
      (p.x - a.x) * (b.x - a.x) + (p.y - a.y) * (b.y - a.y);
  double inward(NormPoint p) =>
      (oppositeEnd.x - oppositeStart.x) * (p.y - oppositeStart.y) -
      (oppositeEnd.y - oppositeStart.y) * (p.x - oppositeStart.x);
  var last = 0.0;
  for (final p in outline.pointsOn(side)) {
    if (along(p) <= last || inward(p) <= 0) return false;
    last = along(p);
  }
  return last < along(b);
}

/// The handle closest to [touch] within [handleReach], or null.
EditorHandle? nearestHandle(
  List<(EditorHandle, Offset)> handles,
  Offset touch,
) {
  EditorHandle? best;
  var bestDistance = handleReach;
  for (final (handle, at) in handles) {
    final distance = (at - touch).distance;
    if (distance <= bestDistance) {
      best = handle;
      bestDistance = distance;
    }
  }
  return best;
}

/// The side whose display curve passes within [handleReach] of [touch], with the closest point on it.
({Side side, Offset at})? sideHit(
  Map<Side, List<Offset>> curves,
  Offset touch,
) {
  ({Side side, Offset at})? best;
  var bestDistance = handleReach;
  for (final MapEntry(key: side, value: curve) in curves.entries) {
    for (var i = 0; i + 1 < curve.length; i++) {
      final at = _closestOnSegment(curve[i], curve[i + 1], touch);
      final distance = (at - touch).distance;
      if (distance <= bestDistance) {
        best = (side: side, at: at);
        bestDistance = distance;
      }
    }
  }
  return best;
}

Offset _closestOnSegment(Offset a, Offset b, Offset p) {
  final ab = b - a;
  final length2 = ab.distanceSquared;
  if (length2 == 0) return a;
  final t = (((p - a).dx * ab.dx + (p - a).dy * ab.dy) / length2).clamp(
    0.0,
    1.0,
  );
  return a + ab * t;
}

/// Centre of a [size]-wide loupe in the top corner across from [finger].
Offset loupeCenter(Size area, Offset finger, double size) {
  final half = size / 2;
  final x = finger.dx < area.width / 2
      ? area.width - AppSpace.s8 - half
      : AppSpace.s8 + half;
  return Offset(x, AppSpace.s8 + half);
}
