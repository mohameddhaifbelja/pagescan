import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:pagescan/detect/cv_trace.dart';
import 'package:pagescan/detect/page_lines.dart';
import 'package:pagescan/detect/polygon.dart';

void main() {
  group('joinSegments', () {
    test('joins segments on one line and adds up their lengths', () {
      final lines = joinSegments([
        (const Pt(0, 10), const Pt(100, 10)),
        (const Pt(150, 11), const Pt(250, 12)),
      ]);
      expect(lines, hasLength(1));
      expect(lines.single.length, closeTo(200, 0.1));
    });

    test('keeps parallel segments ten pixels apart as two lines', () {
      final lines = joinSegments([
        (const Pt(0, 10), const Pt(100, 10)),
        (const Pt(0, 20), const Pt(100, 20)),
      ]);
      expect(lines, hasLength(2));
    });

    test('drops segments shorter than ten pixels', () {
      expect(joinSegments([(const Pt(0, 0), const Pt(9, 0))]), isEmpty);
    });

    test('keeps the 30 longest lines, longest first', () {
      final lines = joinSegments([
        for (var i = 0; i < 40; i++) (Pt(0, i * 20.0), Pt(20.0 + i, i * 20.0)),
      ]);
      expect(lines, hasLength(30));
      expect(lines.first.length, 59);
      expect(lines.last.length, 30);
    });
  });

  test('crossing meets two lines and gives null for parallel ones', () {
    const across = (at: Pt(0, 5), dir: Pt(1, 0), length: 1.0);
    const down = (at: Pt(7, 0), dir: Pt(0, 1), length: 1.0);
    expect(crossing(across, down), const Pt(7, 5));
    expect(crossing(across, across), isNull);
  });

  test('findLines finds the four sides of a bright square', () {
    const size = 200;
    final bytes = Uint8List(size * size)..fillRange(0, size * size, 40);
    for (var y = 50; y < 150; y++) {
      bytes.fillRange(y * size + 50, y * size + 150, 230);
    }
    final gray = grayFromLuma(bytes, size, size, size);
    final lines = findLines(gray);
    gray.dispose();
    bool found(Pt a, Pt b) => lines.any(
      (l) => offsetFrom(l, a).abs() < 1.5 && offsetFrom(l, b).abs() < 1.5,
    );
    expect(found(const Pt(50, 50), const Pt(150, 50)), isTrue);
    expect(found(const Pt(150, 50), const Pt(150, 150)), isTrue);
    expect(found(const Pt(50, 150), const Pt(150, 150)), isTrue);
    expect(found(const Pt(50, 50), const Pt(50, 150)), isTrue);
  });
}
