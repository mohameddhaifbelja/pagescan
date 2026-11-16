import 'dart:math';

import '../../core/model/corners.dart';
import '../../core/model/norm_point.dart';
import '../../core/model/page_outline.dart';

/// The outline drawn over the live preview: small shifts are smoothed, and another region shows only once it repeats.
class SteadyOutline {
  /// Largest corner shift, as a share of the frame, at which a detection still counts as the shown page.
  static const samePage = 0.08;

  /// Corner shift at which the outline jumps fully onto the detection; smaller shifts move it by shift squared over this.
  static const followShift = 0.05;

  /// Detections in a row a different region needs before it replaces the shown one.
  static const switchAfter = 3;

  List<NormPoint>? _shown;
  List<NormPoint>? _candidate;
  int _seen = 0;

  PageOutline? get shown => _outline(_shown);

  /// Takes a detection; returns the straight outline to draw and, unless the detection is a held-back other region, its corners in the drawn order.
  ({PageOutline shown, PageOutline? match}) track(PageOutline detection) {
    final found = detection.corners.asList;
    final shown = _shown;
    if (shown == null) {
      _shown = found;
      return (shown: _outline(found)!, match: _outline(found));
    }
    final aligned = _aligned(found, shown);
    final same = _shift(aligned, shown) <= samePage;
    if (same) {
      _candidate = null;
      _shown = [for (var i = 0; i < 4; i++) _follow(shown[i], aligned[i])];
    }
    final switched = !same && _countCandidate(aligned);
    return (
      shown: _outline(_shown)!,
      match: same || switched ? _outline(aligned) : null,
    );
  }

  void reset() {
    _shown = _candidate = null;
    _seen = 0;
  }

  /// Counts [found] towards a switch; true when it has just replaced the shown outline.
  bool _countCandidate(List<NormPoint> found) {
    final candidate = _candidate;
    final repeats =
        candidate != null &&
        _shift(_aligned(found, candidate), candidate) <= samePage;
    _seen = repeats ? _seen + 1 : 1;
    _candidate = found;
    if (_seen < switchAfter) return false;
    _shown = found;
    _candidate = null;
    return true;
  }

  static NormPoint _follow(NormPoint from, NormPoint to) {
    final weight = min(1.0, _distance(from, to) / followShift);
    return NormPoint(
      from.x + weight * (to.x - from.x),
      from.y + weight * (to.y - from.y),
    );
  }

  /// [found] started at whichever corner lies nearest the matching corner of [to].
  static List<NormPoint> _aligned(List<NormPoint> found, List<NormPoint> to) {
    List<NormPoint> turned(int by) => [
      for (var i = 0; i < 4; i++) found[(i + by) % 4],
    ];
    var best = found;
    for (var by = 1; by < 4; by++) {
      final candidate = turned(by);
      if (_shift(candidate, to) < _shift(best, to)) best = candidate;
    }
    return best;
  }

  static double _shift(List<NormPoint> a, List<NormPoint> b) =>
      [for (var i = 0; i < 4; i++) _distance(a[i], b[i])].reduce(max);

  static double _distance(NormPoint a, NormPoint b) =>
      sqrt(pow(a.x - b.x, 2) + pow(a.y - b.y, 2));

  static PageOutline? _outline(List<NormPoint>? p) => p == null
      ? null
      : PageOutline(
          Corners(
            topLeft: p[0],
            topRight: p[1],
            bottomRight: p[2],
            bottomLeft: p[3],
          ),
        );
}
