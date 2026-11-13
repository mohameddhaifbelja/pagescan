import 'dart:math';

import '../core/model/page_outline.dart';
import 'polygon.dart';

/// How far a side may bow from its chord, as a share of its length, and still look like a page edge.
const maxBowShare = 0.12;

/// A side whose boundary stays within this many pixels, or [_straightShare] of its length, of a line is straight.
const _straightPx = 3.0;
const _straightShare = 0.01;

/// A curve fits a bent side when the boundary stays this close to it: [_fitPx], or [_fitShare] of the side.
const _fitPx = 2.0;
const _fitShare = 0.004;

/// Slots along the side; at least [_tracedShare] of them must hold boundary points.
const _slots = 24;
const _tracedShare = 0.6;

/// Boundary points this close to a corner, as a share of the side, belong to the corner, not the side.
const _cornerShare = 0.04;

/// The control points that bend side [a]-[b] onto [boundary]: empty when it is straight, null when the boundary does not trace it.
List<Pt>? fitSide(Pt a, Pt b, List<Pt> boundary) {
  final side = _SideFrame(a, b);
  final profile = side.profile(boundary);
  if (profile.length < _tracedShare * _slots) return null;
  final straight = max(_straightPx, _straightShare * side.length);
  if (profile.every((s) => s.offset.abs() <= straight)) return const [];
  final tolerance = max(_fitPx, _fitShare * side.length);
  var controls = const <Pt>[];
  for (var count = 1; count <= PageOutline.maxSidePoints; count++) {
    controls = [
      for (var i = 1; i <= count; i++)
        side.at(i / (count + 1), _offsetAt(profile, i / (count + 1))),
    ];
    final curve = sampleCurve([a, ...controls, b]);
    final fits = profile.every(
      (s) => distanceToPolyline(side.at(s.t, s.offset), curve) <= tolerance,
    );
    if (fits) break;
  }
  return controls;
}

/// The line the [boundary] follows along side [a]-[b], as its points over [a] and [b]; null when it bends or is untraced.
(Pt, Pt)? sideLine(Pt a, Pt b, List<Pt> boundary) {
  final side = _SideFrame(a, b);
  final profile = side.profile(boundary);
  if (profile.length < _tracedShare * _slots) return null;
  final n = profile.length;
  final mt = profile.fold(0.0, (s, p) => s + p.t) / n;
  final mo = profile.fold(0.0, (s, p) => s + p.offset) / n;
  var (stt, sto) = (0.0, 0.0);
  for (final p in profile) {
    stt += (p.t - mt) * (p.t - mt);
    sto += (p.t - mt) * (p.offset - mo);
  }
  final slope = sto / stt;
  double line(double t) => mo + slope * (t - mt);
  final straight = max(_straightPx, _straightShare * side.length);
  if (profile.any((p) => (p.offset - line(p.t)).abs() > straight)) {
    return null;
  }
  return (side.at(0, line(0)), side.at(1, line(1)));
}

typedef _Sample = ({double t, double offset});

/// Coordinates along a side: t from 0 at [a] to 1 at [b], offset in pixels to the left of a-b.
class _SideFrame {
  _SideFrame(this.a, Pt b)
    : length = a.distanceTo(b),
      u = (b - a) * (1 / a.distanceTo(b));

  final Pt a;
  final double length;
  final Pt u;

  Pt at(double t, double offset) =>
      a + u * (t * length) + Pt(u.y, -u.x) * offset;

  /// The median offset of the boundary in each slot that holds points near the side.
  List<_Sample> profile(List<Pt> boundary) {
    final slots = List.generate(_slots, (_) => <double>[]);
    for (final p in boundary) {
      final d = p - a;
      final t = (d.x * u.x + d.y * u.y) / length;
      final offset = d.x * u.y - d.y * u.x;
      if (t <= _cornerShare || t >= 1 - _cornerShare) continue;
      if (offset.abs() > maxBowShare * length) continue;
      slots[(t * _slots).floor()].add(offset);
    }
    return [
      for (var i = 0; i < _slots; i++)
        if (slots[i].isNotEmpty)
          (t: (i + 0.5) / _slots, offset: _median(slots[i])),
    ];
  }
}

double _median(List<double> values) {
  final sorted = [...values]..sort();
  return sorted[sorted.length ~/ 2];
}

/// The profile's offset at [t], linear between samples and falling to zero at the corners.
double _offsetAt(List<_Sample> profile, double t) {
  final samples = [(t: 0.0, offset: 0.0), ...profile, (t: 1.0, offset: 0.0)];
  for (var i = 0; i + 1 < samples.length; i++) {
    final (lo, hi) = (samples[i], samples[i + 1]);
    if (t <= hi.t) {
      return lo.offset + (hi.offset - lo.offset) * (t - lo.t) / (hi.t - lo.t);
    }
  }
  return 0;
}
