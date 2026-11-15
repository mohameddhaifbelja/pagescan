import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:pagescan/detect/page_lines.dart';
import 'package:pagescan/detect/polygon.dart';
import 'package:pagescan/detect/quad_search.dart';

const _w = 200;
const _h = 160;

/// A grey image with a [page] grey rectangle from (40, 30) to (160, 130).
SideEvidence _evidence({int desk = 40, int page = 230}) {
  final pixels = Uint8List(_w * _h)..fillRange(0, _w * _h, desk);
  for (var y = 30; y < 130; y++) {
    pixels.fillRange(y * _w + 40, y * _w + 160, page);
  }
  return SideEvidence(pixels, _w, _h, 1);
}

Line _line(Pt a, Pt b) {
  final length = a.distanceTo(b);
  return (at: a, dir: (b - a) * (1 / length), length: length);
}

final _pageLines = [
  _line(const Pt(40, 30), const Pt(160, 30)),
  _line(const Pt(160, 30), const Pt(160, 130)),
  _line(const Pt(40, 130), const Pt(160, 130)),
  _line(const Pt(40, 30), const Pt(40, 130)),
];

List<Line> _rect(double x0, double y0, double x1, double y1) => [
  _line(Pt(x0, y0), Pt(x1, y0)),
  _line(Pt(x1, y0), Pt(x1, y1)),
  _line(Pt(x0, y1), Pt(x1, y1)),
  _line(Pt(x0, y0), Pt(x0, y1)),
];

void main() {
  group('SideEvidence.support', () {
    test('is full along the page edge', () {
      expect(_evidence().support(const Pt(40, 30), const Pt(160, 30)), 1);
    });

    test('is nil across flat colour', () {
      expect(_evidence().support(const Pt(60, 80), const Pt(140, 80)), 0);
    });

    test('is a half for a side on the image edge', () {
      expect(_evidence().support(const Pt(0, 0), const Pt(0, _h - 1)), 0.5);
    });

    test('is nil for a side running past the page edge for its last third', () {
      expect(_evidence().support(const Pt(100, 30), const Pt(199, 30)), 0);
    });

    test('rejects pixels that do not fill the image', () {
      expect(() => SideEvidence(Uint8List(10), 4, 4, 1), throwsArgumentError);
    });
  });

  group('bestQuad', () {
    test('finds the page among its sides and a stray line', () {
      final quad = bestQuad([
        ..._pageLines,
        _line(const Pt(0, 80), const Pt(199, 85)),
      ], _evidence())!;
      const expected = [Pt(40, 30), Pt(160, 30), Pt(160, 130), Pt(40, 130)];
      for (var i = 0; i < 4; i++) {
        expect(quad[i].distanceTo(expected[i]), lessThan(0.5));
      }
    });

    test('gives null when the lines enclose no colour change', () {
      expect(bestQuad(_pageLines, _evidence(page: 40)), isNull);
    });

    test('gives null for a region under a tenth of the image', () {
      final small = [
        _line(const Pt(90, 70), const Pt(110, 70)),
        _line(const Pt(110, 70), const Pt(110, 90)),
        _line(const Pt(90, 90), const Pt(110, 90)),
        _line(const Pt(90, 70), const Pt(90, 90)),
      ];
      expect(bestQuad(small, _evidence()), isNull);
    });

    test('closes a page cut by the frame with the image edge', () {
      final pixels = Uint8List(_w * _h)..fillRange(0, _w * _h, 40);
      for (var y = 30; y < _h; y++) {
        pixels.fillRange(y * _w + 40, y * _w + 160, 230);
      }
      final quad = bestQuad([
        _pageLines[0],
        _pageLines[1],
        _pageLines[3],
      ], SideEvidence(pixels, _w, _h, 1))!;
      const expected = [
        Pt(40, 30),
        Pt(160, 30),
        Pt(160, _h - 1),
        Pt(40, _h - 1),
      ];
      for (var i = 0; i < 4; i++) {
        expect(quad[i].distanceTo(expected[i]), lessThan(0.5));
      }
    });

    test('gives null for a region closed by two image edges', () {
      final pixels = Uint8List(_w * _h)..fillRange(30 * _w, _h * _w, 230);
      final quad = bestQuad([
        _line(const Pt(0, 30), const Pt(199, 30)),
        _line(const Pt(100, 0), const Pt(100, 159)),
      ], SideEvidence(pixels, _w, _h, 1));
      expect(quad, isNull);
    });

    test('keeps a side with half support that is not on the image edge', () {
      final pixels = Uint8List(_w * _h)..fillRange(0, _w * _h, 40);
      for (var y = 30; y < _h; y++) {
        pixels.fillRange(y * _w + 40, y * _w + 160, 230);
      }
      const a = Pt(40, 30);
      const b = Pt(40, _h - 1.0);
      final length = a.distanceTo(b);
      const samples = 64;
      for (var k = 1; k < samples; k += 2) {
        final y = (30 + length * (0.08 + 0.84 * k / (samples - 1))).round();
        pixels[y * _w + 44] = 40;
      }
      final evidence = SideEvidence(pixels, _w, _h, 1);
      expect(evidence.support(a, b), 0.5);
      final quad = bestQuad([
        _pageLines[0],
        _pageLines[1],
        _pageLines[3],
      ], evidence);
      expect(quad, isNotNull);
    });

    test('scores a page by its weakest side to the third power', () {
      const w = 200, h = 160;
      final pixels = Uint8List(w * h)..fillRange(0, w * h, 40);
      for (var y = 0; y < h; y++) {
        for (var x = 0; x < w; x++) {
          final outside = x < 10 || x > 190 || y < 10 || y > 150;
          final along = (y < 10 || y > 150) ? x : y;
          if (outside && along % 10 < 8) pixels[y * w + x] = 230;
          if (x >= 70 && x < 170 && y >= 48 && y < 112) pixels[y * w + x] = 230;
        }
      }
      final quad = bestQuad([
        ..._rect(10, 10, 190, 150),
        ..._rect(70, 48, 170, 112),
      ], SideEvidence(pixels, w, h, 1))!;
      const expected = [Pt(70, 48), Pt(170, 48), Pt(170, 112), Pt(70, 112)];
      for (var i = 0; i < 4; i++) {
        expect(quad[i].distanceTo(expected[i]), lessThan(0.5));
      }
    });

    test('gives null for a sliver whose corner is under 45 degrees', () {
      const sliver = [Pt(110, 10), Pt(169, 112), Pt(25, 36), Pt(10, 10)];
      final pixels = Uint8List(_w * _h)..fillRange(0, _w * _h, 40);
      for (var y = 0; y < _h; y++) {
        for (var x = 0; x < _w; x++) {
          final turns = [
            for (var i = 0; i < 4; i++)
              (sliver[(i + 1) % 4].x - sliver[i].x) * (y - sliver[i].y) -
                  (sliver[(i + 1) % 4].y - sliver[i].y) * (x - sliver[i].x),
          ];
          if (turns.every((t) => t >= 0) || turns.every((t) => t <= 0)) {
            pixels[y * _w + x] = 230;
          }
        }
      }
      final sides = [
        for (var i = 0; i < 4; i++) _line(sliver[i], sliver[(i + 1) % 4]),
      ];
      final lines = [sides[3], sides[1], sides[0], sides[2]];
      expect(bestQuad(lines, SideEvidence(pixels, _w, _h, 1)), isNull);
    });
  });
}
