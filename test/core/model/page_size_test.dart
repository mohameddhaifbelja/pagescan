import 'package:flutter_test/flutter_test.dart';
import 'package:pagescan/core/model/page_size.dart';

void main() {
  test('A4 and Letter have their ISO and ANSI dimensions', () {
    expect((const A4().widthMm, const A4().heightMm), (210.0, 297.0));
    expect((const Letter().widthMm, const Letter().heightMm), (215.9, 279.4));
  });

  test('toPixels rounds millimetres at the given dpi', () {
    expect(const A4().toPixels(300), const PixelSize(2480, 3508));
    expect(const Letter().toPixels(300), const PixelSize(2550, 3300));
    expect(CustomPageSize(100, 50).toPixels(254), const PixelSize(1000, 500));
  });

  test('toPixels rejects a non-positive dpi', () {
    expect(() => const A4().toPixels(0), throwsArgumentError);
  });

  test('CustomPageSize rejects non-positive dimensions', () {
    expect(() => CustomPageSize(0, 100), throwsArgumentError);
    expect(() => CustomPageSize(100, -1), throwsArgumentError);
    expect(() => CustomPageSize(double.nan, 100), throwsArgumentError);
  });

  test('page sizes have value equality', () {
    expect(const A4(), const A4());
    expect(CustomPageSize(100, 50), CustomPageSize(100, 50));
    expect(CustomPageSize(100, 50), isNot(CustomPageSize(50, 100)));
    expect(CustomPageSize(210, 297), isNot(const A4()));
  });
}
