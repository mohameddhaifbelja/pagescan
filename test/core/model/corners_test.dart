import 'package:flutter_test/flutter_test.dart';
import 'package:pagescan/core/model/corners.dart';
import 'package:pagescan/core/model/norm_point.dart';

const tl = NormPoint(0.1, 0.1);
const tr = NormPoint(0.9, 0.15);
const br = NormPoint(0.85, 0.9);
const bl = NormPoint(0.15, 0.95);

void main() {
  test('NormPoint has value equality', () {
    expect(const NormPoint(0.2, 0.3), const NormPoint(0.2, 0.3));
    expect(
      const NormPoint(0.2, 0.3).hashCode,
      const NormPoint(0.2, 0.3).hashCode,
    );
    expect(const NormPoint(0.2, 0.3), isNot(const NormPoint(0.3, 0.2)));
  });

  group('Corners.fromUnordered', () {
    test('orders shuffled points into TL, TR, BR, BL', () {
      final corners = Corners.fromUnordered([br, tl, bl, tr]);

      expect(corners.asList, [tl, tr, br, bl]);
    });

    test('orders a quad rotated by 45 degrees', () {
      const top = NormPoint(0.5, 0.1);
      const right = NormPoint(0.9, 0.5);
      const bottom = NormPoint(0.5, 0.9);
      const left = NormPoint(0.1, 0.5);

      final corners = Corners.fromUnordered([bottom, left, top, right]);

      expect(corners.asList, [left, top, right, bottom]);
    });

    test('throws unless given exactly four points', () {
      expect(() => Corners.fromUnordered([tl, tr, br]), throwsArgumentError);
      expect(
        () => Corners.fromUnordered([tl, tr, br, bl, tl]),
        throwsArgumentError,
      );
    });
  });

  group('isConvex', () {
    test('is true for a document quad', () {
      expect(Corners.fromUnordered([tl, tr, br, bl]).isConvex, isTrue);
    });

    test('is false when a corner is dragged inside the quad', () {
      final dented = Corners.inset().copyWithCorner(
        2,
        const NormPoint(0.3, 0.3),
      );

      expect(dented.isConvex, isFalse);
    });

    test('is false when two corners are swapped into a bowtie', () {
      const bowtie = Corners(
        topLeft: tl,
        topRight: br,
        bottomRight: tr,
        bottomLeft: bl,
      );

      expect(bowtie.isConvex, isFalse);
    });
  });

  test('inset places corners the given fraction from each edge', () {
    expect(Corners.inset().asList, const [
      NormPoint(0.1, 0.1),
      NormPoint(0.9, 0.1),
      NormPoint(0.9, 0.9),
      NormPoint(0.1, 0.9),
    ]);
    expect(Corners.inset(0.25).topRight, const NormPoint(0.75, 0.25));
  });

  test('inset rejects fractions outside [0, 0.5)', () {
    expect(() => Corners.inset(-0.1), throwsArgumentError);
    expect(() => Corners.inset(0.5), throwsArgumentError);
  });

  test('copyWithCorner replaces one corner by TL, TR, BR, BL index', () {
    const p = NormPoint(0.5, 0.5);
    final base = Corners.inset();

    expect(base.copyWithCorner(0, p).topLeft, p);
    expect(base.copyWithCorner(1, p).topRight, p);
    expect(base.copyWithCorner(2, p).bottomRight, p);
    expect(base.copyWithCorner(3, p).bottomLeft, p);
    expect(base.copyWithCorner(3, p).topLeft, base.topLeft);
  });

  test('copyWithCorner throws RangeError for an index outside 0..3', () {
    expect(
      () => Corners.inset().copyWithCorner(4, tl),
      throwsA(isA<RangeError>()),
    );
    expect(
      () => Corners.inset().copyWithCorner(-1, tl),
      throwsA(isA<RangeError>()),
    );
  });

  test('Corners has value equality', () {
    expect(Corners.inset(), Corners.inset());
    expect(Corners.inset().hashCode, Corners.inset().hashCode);
  });
}
