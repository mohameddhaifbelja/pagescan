import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:pagescan/core/model/corners.dart';
import 'package:pagescan/core/model/norm_point.dart';
import 'package:pagescan/core/model/page_outline.dart';
import 'package:pagescan/ui/camera/steady_outline.dart';

PageOutline quad(List<NormPoint> p, {List<NormPoint> top = const []}) =>
    PageOutline(
      Corners(
        topLeft: p[0],
        topRight: p[1],
        bottomRight: p[2],
        bottomLeft: p[3],
      ),
      top: top,
    );

const page = [
  NormPoint(0.2, 0.15),
  NormPoint(0.8, 0.2),
  NormPoint(0.75, 0.85),
  NormPoint(0.25, 0.8),
];

List<NormPoint> moved(List<NormPoint> p, double dx, double dy) => [
  for (final c in p) NormPoint(c.x + dx, c.y + dy),
];

/// Largest corner distance between two outlines, corner for corner.
double shift(PageOutline a, PageOutline b) {
  final from = a.corners.asList;
  final to = b.corners.asList;
  return [
    for (var i = 0; i < 4; i++)
      sqrt(pow(from[i].x - to[i].x, 2) + pow(from[i].y - to[i].y, 2)),
  ].reduce(max);
}

void main() {
  test(
    'noise of 0.01 around a fixed page moves the outline by under 0.008 a detection',
    () {
      final random = Random(7);
      double wobble() => (random.nextDouble() * 2 - 1) * 0.01;
      final live = SteadyOutline();
      var biggestRawStep = 0.0;
      var biggestShownStep = 0.0;
      PageOutline? lastRaw;
      PageOutline? lastShown;
      for (var i = 0; i < 300; i++) {
        final raw = quad([
          for (final c in page) NormPoint(c.x + wobble(), c.y + wobble()),
        ]);
        final shown = live.track(raw).shown;
        if (i > 10) {
          biggestRawStep = max(biggestRawStep, shift(raw, lastRaw!));
          biggestShownStep = max(biggestShownStep, shift(shown, lastShown!));
          expect(shift(shown, quad(page)), lessThan(0.012));
        }
        lastRaw = raw;
        lastShown = shown;
      }
      expect(biggestRawStep, greaterThan(0.02));
      expect(biggestShownStep, lessThan(0.008));
    },
  );

  test('a slow drift of 0.01 a detection is followed within 0.015', () {
    final live = SteadyOutline()..track(quad(page));
    late PageOutline target;
    for (var i = 1; i <= 30; i++) {
      target = quad(moved(page, 0.01 * i, 0));
      expect(shift(live.track(target).shown, target), lessThan(0.015));
    }
    for (var i = 0; i < 5; i++) {
      live.track(target);
    }
    expect(shift(live.shown!, target), lessThan(0.007));
  });

  test(
    'one outlier detection in a steady run leaves the outline unchanged',
    () {
      final live = SteadyOutline()..track(quad(page));
      final other = quad(moved(page, 0.2, 0.1));

      expect(live.track(other).shown, quad(page));
      expect(live.track(quad(page)).shown, quad(page));
      expect(live.track(other).shown, quad(page));
      expect(live.track(other).shown, quad(page));
      expect(live.track(quad(page)).shown, quad(page));
    },
  );

  test(
    'a new region seen on ${SteadyOutline.switchAfter} detections in a row replaces the old',
    () {
      expect(SteadyOutline.switchAfter, 3);
      final live = SteadyOutline()..track(quad(page));
      final other = quad(moved(page, 0.2, 0.1));

      expect(live.track(other).shown, quad(page));
      expect(live.track(quad(moved(page, 0.205, 0.1))).shown, quad(page));
      expect(shift(live.track(other).shown, other), lessThan(0.01));
    },
  );

  test('two different outliers in a row do not count as one new region', () {
    final live = SteadyOutline()..track(quad(page));

    live
      ..track(quad(moved(page, 0.2, 0.1)))
      ..track(quad(moved(page, -0.15, 0)));

    expect(live.track(quad(moved(page, 0.2, 0.1))).shown, quad(page));
  });

  test('the same corners listed from another start are the same page', () {
    final live = SteadyOutline()..track(quad(page));
    final rotated = [page[2], page[3], page[0], page[1]];

    for (var i = 0; i < 4; i++) {
      expect(live.track(quad(rotated)).shown, quad(page));
    }
    final nudged = live.track(quad(moved(rotated, 0.03, 0))).shown;
    expect(nudged.corners.topLeft.x, greaterThan(page[0].x));
    expect(nudged.corners.topLeft.y, page[0].y);
  });

  test(
    'a match is the detection in drawn order, and none while another region is held back',
    () {
      final live = SteadyOutline()..track(quad(page));
      final other = quad(moved(page, 0.2, 0.1));

      expect(
        live.track(quad([page[1], page[2], page[3], page[0]])).match,
        quad(page),
      );
      expect(live.track(other).match, isNull);
      expect(live.track(other).match, isNull);
      expect(live.track(other).match, other);
    },
  );

  test('the live outline is drawn straight', () {
    final live = SteadyOutline();

    final shown = live
        .track(quad(page, top: const [NormPoint(0.5, 0.12)]))
        .shown;

    expect(shown, quad(page));
  });

  test('after a reset the next detection shows at once', () {
    final live = SteadyOutline()..track(quad(page));

    live.reset();
    final other = quad(moved(page, 0.2, 0.1));

    expect(live.shown, isNull);
    expect(live.track(other).shown, other);
  });
}
