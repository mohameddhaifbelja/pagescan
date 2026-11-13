import 'dart:io';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:pagescan/core/model/corners.dart';
import 'package:pagescan/core/model/norm_point.dart';
import 'package:pagescan/core/model/page_outline.dart';
import 'package:pagescan/detect/polygon.dart';
import 'package:pagescan/testing/fakes.dart';

import '../../tool/detect_eval.dart';

final _fixture = File('test/detect/fixtures/eval/truth.json');

/// A truth.json in a temporary folder holding one [width] x [height] photo with [corners] in pixels.
File _truth(int width, int height, List<Pt> corners, {double? tolerance}) {
  final dir = Directory.systemTemp.createTempSync('eval');
  addTearDown(() => dir.deleteSync(recursive: true));
  final points = [for (final p in corners) '[${p.x}, ${p.y}]'].join(', ');
  return File('${dir.path}/truth.json')..writeAsStringSync('''
{${tolerance == null ? '' : '"tolerance": $tolerance, '}"photos": [{"file": "p.jpg", "width": $width, "height": $height,
 "corners": [$points]}]}''');
}

/// The outline a detector reports for pixel [corners]: clockwise, starting top-left in pixel space.
PageOutline _detected(int width, int height, List<Pt> corners) {
  final [tl, tr, br, bl] = [
    for (final p in startAtTopLeft(convexHull(corners)))
      NormPoint(p.x / width, p.y / height),
  ];
  return PageOutline(
    Corners(topLeft: tl, topRight: tr, bottomRight: br, bottomLeft: bl),
  );
}

const _square = [Pt(100, 200), Pt(900, 200), Pt(900, 1800), Pt(100, 1800)];

void main() {
  test('fails a photo where the detector finds nothing', () async {
    final results = await evaluate(_fixture, FakePageDetector());
    expect(results.first.note, 'no page found');
    expect(results.first.pass, isFalse);
  });

  test('fails a page found where the truth says there is none', () async {
    final anywhere = PageOutline(Corners.inset());
    final results = await evaluate(_fixture, FakePageDetector(anywhere));
    expect(results[1].pass, isFalse);
    expect(results[1].note, 'found a page where none is');
    expect(results[1].found, isTrue);
    expect(report([results[1]]), endsWith('wrong page found 1/1'));
  });

  test('rejects ground truth without four corners', () {
    expect(
      () => PhotoTruth.fromJson({
        'file': 'x.jpg',
        'width': 10,
        'height': 10,
        'corners': [
          [1, 1],
        ],
      }),
      throwsFormatException,
    );
  });

  test('compares corners in pixels of the upright photo', () async {
    final found = PageOutline(
      const Corners(
        topLeft: NormPoint(0.1, 0.104),
        topRight: NormPoint(0.9, 0.1),
        bottomRight: NormPoint(0.9, 0.9),
        bottomLeft: NormPoint(0.1, 0.9),
      ),
    );
    final truth = _truth(1000, 2000, _square, tolerance: 0.005);
    final [result] = await evaluate(truth, FakePageDetector(found));
    expect(result.worstPx, closeTo(8, 1e-6));
    expect(result.pass, isTrue);
  });

  test('fails a page found further off than the tolerance', () async {
    final shifted = [for (final p in _square) p + const Pt(12, 0)];
    final truth = _truth(1000, 2000, _square, tolerance: 0.005);
    final [result] = await evaluate(
      truth,
      FakePageDetector(_detected(1000, 2000, shifted)),
    );
    expect(result.worstPx, closeTo(12, 1e-6));
    expect(result.pass, isFalse);
  });

  test('takes the truth corners in any order', () async {
    final scrambled = [_square[2], _square[0], _square[3], _square[1]];
    final [result] = await evaluate(
      _truth(1000, 2000, scrambled),
      FakePageDetector(_detected(1000, 2000, _square)),
    );
    expect(result.worstPx, closeTo(0, 1e-6));
  });

  test(
    'matches a page turned 50 degrees whichever corner each list starts at',
    () async {
      final turned = [
        for (final (x, y) in [(-1, -1), (1, -1), (1, 1), (-1, 1)])
          Pt(
            150 + 110 * x * cos(-0.87) - 80 * y * sin(-0.87),
            200 + 110 * x * sin(-0.87) + 80 * y * cos(-0.87),
          ),
      ];
      final [result] = await evaluate(
        _truth(300, 400, turned),
        FakePageDetector(_detected(300, 400, turned)),
      );
      expect(result.worstPx, closeTo(0, 1e-6));
      expect(result.pass, isTrue);
    },
  );

  test('defaults the tolerance to 30 px on a 3072 x 4080 photo', () async {
    final page = [Pt(400, 400), Pt(2600, 400), Pt(2600, 3600), Pt(400, 3600)];
    Future<bool> passes(double dx) async {
      final moved = [for (final p in page) p + Pt(dx, 0)];
      final [result] = await evaluate(
        _truth(3072, 4080, page),
        FakePageDetector(_detected(3072, 4080, moved)),
      );
      return result.pass;
    }

    expect(await passes(29.5), isTrue);
    expect(await passes(30.5), isFalse);
  });

  test(
    'reports how many photos got a wrong page beside the hit rate',
    () async {
      final lines = report([
        (file: 'a.jpg', pass: true, found: true, worstPx: 2.0, note: 'ok'),
        (file: 'b.jpg', pass: false, found: true, worstPx: 90.0, note: 'off'),
        (file: 'c.jpg', pass: false, found: true, worstPx: null, note: 'extra'),
        (file: 'd.jpg', pass: false, found: false, worstPx: null, note: 'none'),
      ]).split('\n');
      expect(
        lines.last,
        'hit rate 1/4 = 25.0% (bar 90%: not met); wrong page found 2/4',
      );
    },
  );

  test('passes a page turned 45 degrees whose top-left corner ties', () async {
    // Truth starts at the top corner, the found outline at the left one: a few px apart either way.
    const truth = [Pt(150, 49), Pt(250, 150), Pt(150, 250), Pt(50, 150)];
    const found = [Pt(152, 51), Pt(250, 152), Pt(150, 250), Pt(50, 148)];
    final [result] = await evaluate(
      _truth(300, 400, truth, tolerance: 0.02),
      FakePageDetector(_detected(300, 400, found)),
    );
    expect(result.worstPx, lessThan(3));
    expect(result.pass, isTrue);
  });

  test(
    'fails an upright page found starting at its top-right corner',
    () async {
      final [tl, tr, br, bl] = [
        for (final p in _square) NormPoint(p.x / 1000, p.y / 2000),
      ];
      final turned = PageOutline(
        Corners(topLeft: tr, topRight: br, bottomRight: bl, bottomLeft: tl),
      );
      final [result] = await evaluate(
        _truth(1000, 2000, _square),
        FakePageDetector(turned),
      );
      expect(result.pass, isFalse);
    },
  );
}
