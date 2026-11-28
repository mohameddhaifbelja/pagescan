import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pagescan/core/model/corners.dart';
import 'package:pagescan/core/model/norm_point.dart';
import 'package:pagescan/core/model/page_outline.dart';
import 'package:pagescan/core/model/page_size.dart';
import 'package:pagescan/core/model/page_size_choice.dart';
import 'package:pagescan/flatten/output_size.dart';

const _imageW = 4000;
const _imageH = 3000;

/// An A4 sheet (mm) tilted [pitch] and [yaw] degrees, seen by a pinhole camera of focal [f] px.
PageOutline _photographedA4({
  required double pitch,
  required double yaw,
  required double f,
  double distance = 520,
  math.Random? noise,
}) {
  final a = pitch * math.pi / 180;
  final b = yaw * math.pi / 180;
  NormPoint project(double x, double y) {
    final x1 = x * math.cos(b);
    final z1 = -x * math.sin(b);
    final y2 = y * math.cos(a) - z1 * math.sin(a);
    final z2 = y * math.sin(a) + z1 * math.cos(a) + distance;
    double jitter() => noise == null ? 0 : (noise.nextDouble() * 2 - 1) * 2;
    return NormPoint(
      (f * x1 / z2 + _imageW / 2 + jitter()) / _imageW,
      (f * y2 / z2 + _imageH / 2 + jitter()) / _imageH,
    );
  }

  return PageOutline(
    Corners(
      topLeft: project(-105, -148.5),
      topRight: project(105, -148.5),
      bottomRight: project(105, 148.5),
      bottomLeft: project(-105, 148.5),
    ),
  );
}

double _aspect(PixelSize s) => s.width / s.height;

double _sideAverageAspect(PageOutline o) {
  double len(NormPoint a, NormPoint b) => math.sqrt(
    math.pow((b.x - a.x) * _imageW, 2) + math.pow((b.y - a.y) * _imageH, 2),
  );
  final c = o.corners;
  return (len(c.topLeft, c.topRight) + len(c.bottomLeft, c.bottomRight)) /
      (len(c.topLeft, c.bottomLeft) + len(c.topRight, c.bottomRight));
}

const _a4Aspect = 210 / 297;

/// The lens outputSize assumes: 0.555 of the 5000 px diagonal.
const _assumedLens = 2775.0;

void main() {
  test('a fixed size never samples finer than the photo or 300 dpi', () {
    // About 1000 px across a sheet, so well under 300 dpi.
    final outline = PageOutline(Corners.inset(0.2));
    final size = outputSize(outline, const FixedPageSize(A4()), 1600, 1400);
    // The 840 px of page height limits it: 840 / 11.69 in = 71.85 dpi.
    expect(size, const PixelSize(594, 840));
    expect(
      outputSize(
        PageOutline(Corners.inset(0)),
        const FixedPageSize(A4()),
        6000,
        8000,
      ),
      const A4().toPixels(300),
    );
  });

  test('a tiny outline still gives at least one pixel each way', () {
    final tiny = PageOutline(Corners.inset(0.4999));
    final size = outputSize(tiny, const FixedPageSize(Letter()), 100, 100);
    expect(size.width, greaterThanOrEqualTo(1));
    expect(size.height, greaterThanOrEqualTo(1));
  });

  double aspectError(PageOutline outline) {
    final size = outputSize(outline, const AutoPageSize(), _imageW, _imageH);
    return (_aspect(size) - _a4Aspect).abs() / _a4Aspect;
  }

  test('auto recovers the A4 aspect through perspective', () {
    final outline = _photographedA4(pitch: 35, yaw: 20, f: _assumedLens);
    expect(outline.isValid, isTrue);
    final error = aspectError(outline);
    final naiveError =
        (_sideAverageAspect(outline) - _a4Aspect).abs() / _a4Aspect;
    debugPrint(
      'auto aspect error ${(error * 100).toStringAsFixed(2)}% '
      '(side average alone ${(naiveError * 100).toStringAsFixed(2)}%)',
    );
    expect(error, lessThan(0.01));
    expect(naiveError, greaterThan(0.05), reason: 'the tilt is strong');
  });

  test('auto stays close with 2 px of corner noise in a pitch-only shot', () {
    final noise = math.Random(7);
    var worst = 0.0;
    for (var i = 0; i < 200; i++) {
      final outline = _photographedA4(
        pitch: 35,
        yaw: 0,
        f: _assumedLens,
        noise: noise,
      );
      worst = math.max(worst, aspectError(outline));
    }
    debugPrint('noisy pitch-only worst ${(worst * 100).toStringAsFixed(2)}%');
    expect(worst, lessThan(0.015));
  });

  test('auto degrades gently when the real lens is 22% longer', () {
    final error = aspectError(_photographedA4(pitch: 35, yaw: 20, f: 3400));
    debugPrint('lens 22% off: ${(error * 100).toStringAsFixed(2)}%');
    expect(error, lessThan(0.08));
  });

  test('auto of a fronto-parallel page keeps its proportions', () {
    final outline = _photographedA4(pitch: 0, yaw: 0, f: 3000);
    final size = outputSize(outline, const AutoPageSize(), _imageW, _imageH);
    expect(_aspect(size), closeTo(_a4Aspect, 0.003));
  });

  test('auto measures a curled side along its curve', () {
    final flat = PageOutline(Corners.inset(0.2));
    final bowed = PageOutline(
      Corners.inset(0.2),
      top: const [NormPoint(0.5, 0.1)],
      bottom: const [NormPoint(0.5, 0.7)],
    );
    final flatSize = outputSize(flat, const AutoPageSize(), 1000, 1000);
    final bowedSize = outputSize(bowed, const AutoPageSize(), 1000, 1000);
    expect(bowedSize.width, greaterThan(flatSize.width));
    expect(flatSize, const PixelSize(600, 600));
  });

  test('auto recovers the A4 aspect under the lens the EXIF names', () {
    // A 13 mm equivalent ultrawide: 13 / 43.27 of the 5000 px diagonal.
    final outline = _photographedA4(pitch: 35, yaw: 20, f: 1502);
    final assumed = aspectError(outline);
    final size = outputSize(
      outline,
      const AutoPageSize(),
      _imageW,
      _imageH,
      focal35mm: 13,
    );
    final told = (_aspect(size) - _a4Aspect).abs() / _a4Aspect;
    debugPrint(
      'ultrawide: assumed ${(assumed * 100).toStringAsFixed(2)}%, '
      'from EXIF ${(told * 100).toStringAsFixed(2)}%',
    );
    expect(assumed, greaterThan(0.03), reason: 'the 24 mm guess is off');
    expect(told, lessThan(0.01));
  });

  test('an implausible EXIF focal falls back to the typical lens', () {
    final outline = _photographedA4(pitch: 35, yaw: 20, f: _assumedLens);
    for (final focal in [0, 2, 5000]) {
      final size = outputSize(
        outline,
        const AutoPageSize(),
        _imageW,
        _imageH,
        focal35mm: focal,
      );
      expect(
        size,
        outputSize(outline, const AutoPageSize(), _imageW, _imageH),
        reason: '$focal mm',
      );
    }
  });
}
