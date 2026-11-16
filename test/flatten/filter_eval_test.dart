import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:pagescan/imaging/raster.dart';

import '../../tool/filter_eval.dart';

/// A [w] x [h] gray page of [paper] with [dark] pixels set to [ink].
Raster _page(
  int w,
  int h, {
  int paper = 255,
  int ink = 0,
  bool Function(int, int)? dark,
}) {
  final bytes = Uint8List(w * h);
  for (var y = 0; y < h; y++) {
    for (var x = 0; x < w; x++) {
      bytes[y * w + x] = (dark?.call(x, y) ?? false) ? ink : paper;
    }
  }
  return Raster(w, h, 1, bytes);
}

void main() {
  test('paper brightness is the median of the brightest half', () {
    expect(measure(_page(100, 100, paper: 200)).paper, 200);
    final mostlyInk = _page(100, 100, paper: 240, dark: (x, y) => x < 60);
    expect(measure(mostlyInk).paper, 240);
  });

  test('paper evenness ignores a small shadow and sees a large one', () {
    Raster shadowed(int columns) {
      final bytes = Uint8List(160 * 160);
      for (var i = 0; i < bytes.length; i++) {
        bytes[i] = i % 160 < columns * 10 ? 150 : 250;
      }
      return Raster(160, 160, 1, bytes);
    }

    expect(measure(_page(160, 160, paper: 230)).evenness, 0);
    expect(measure(shadowed(1)).evenness, 0, reason: '1 of 16 columns');
    expect(measure(shadowed(3)).evenness, 100, reason: '3 of 16 columns');
    expect(measure(shadowed(8)).evenness, 100, reason: '8 of 16 columns');
  });

  test('specks count small isolated dark blobs per megapixel only', () {
    bool box(int x, int y, int cx, int cy, int size) =>
        x >= cx && x < cx + size && y >= cy && y < cy + size;
    bool dots(int x, int y) => box(x, y, 100, 100, 2) || box(x, y, 900, 500, 2);
    expect(measure(_page(2000, 1000, dark: dots)).specks, 1.0);
    final withBlock = _page(
      2000,
      1000,
      dark: (x, y) => dots(x, y) || box(x, y, 1400, 300, 30),
    );
    expect(
      measure(withBlock).specks,
      1.0,
      reason: 'a 30 x 30 block is no speck',
    );
    final gray = _page(
      2000,
      1000,
      ink: 100,
      dark: (x, y) => box(x, y, 500, 500, 2),
    );
    expect(measure(gray).specks, 0.5, reason: 'a dot of 100 is dark enough');
    final dotBesideStroke = _page(
      1000,
      1000,
      dark: (x, y) =>
          box(x, y, 100, 100, 2) || (x >= 104 && x < 110 && y >= 90 && y < 140),
    );
    expect(measure(dotBesideStroke).specks, 0);
  });

  test('midtones exclude the near-black and near-white levels themselves', () {
    expect(measure(_page(100, 100, dark: (x, y) => x < 30)).midtones, 0);
    final bytes = Uint8List(100 * 100);
    for (var i = 0; i < bytes.length; i++) {
      bytes[i] = const [32, 33, 223, 224][i ~/ 2500];
    }
    expect(measure(Raster(100, 100, 1, bytes)).midtones, 0.5);
  });

  test('a sheet sets pages side by side in RGB at the tallest height', () {
    final sheet = sideBySide([
      Raster(4, 3, 3, Uint8List(36)),
      _page(2, 2, paper: 100),
    ]);
    expect((sheet.width, sheet.height, sheet.channels), (4 + 2 + gap, 3, 3));
    expect(sheet.bytes[0], 0, reason: 'first page');
    expect(sheet.bytes[4 * 3], 255, reason: 'white gap');
    expect(sheet.bytes[(4 + gap) * 3], 100, reason: 'second page');
    expect(sheet.bytes[(2 * sheet.width + 4 + gap) * 3], 255, reason: 'below');
  });

  group('the out folder', () {
    late Directory outside;
    setUp(() => outside = Directory.systemTemp.createTempSync('eval_out'));
    tearDown(() => outside.deleteSync(recursive: true));
    final repo = Directory.current.resolveSymbolicLinksSync();

    test('is refused when it is the repo root', () {
      expect(() => outsideRepo(repo), throwsArgumentError);
    });

    test('is refused when a ../ path leads back into the repo', () {
      final back = '${outside.path}/${'../' * 12}${repo.substring(1)}/dd';
      expect(() => outsideRepo(back), throwsArgumentError);
      expect(Directory('$repo/dd').existsSync(), isFalse);
    });

    test('is accepted and created outside the repo', () {
      expect(outsideRepo('${outside.path}/sheets').existsSync(), isTrue);
    });
  });
}
