import 'package:flutter_test/flutter_test.dart';
import 'package:pagescan/ui/library/relative_date.dart';

void main() {
  final now = DateTime(2026, 11, 13, 9, 30);

  test('a time earlier the same day is today', () {
    expect(relativeDate(DateTime(2026, 11, 13, 0, 1), now), 'today');
  });

  test('any time the day before is yesterday', () {
    expect(relativeDate(DateTime(2026, 11, 12, 23, 59), now), 'yesterday');
    expect(relativeDate(DateTime(2026, 11, 12), now), 'yesterday');
  });

  test('older dates this year read as day and short month', () {
    expect(relativeDate(DateTime(2026, 11, 9, 18), now), '9 Nov');
    expect(relativeDate(DateTime(2026, 1, 31), now), '31 Jan');
  });

  test('dates from another year carry the year', () {
    expect(relativeDate(DateTime(2025, 12, 31), now), '31 Dec 2025');
  });

  test('yesterday holds across a daylight saving change', () {
    expect(
      relativeDate(DateTime(2026, 3, 29, 0, 30), DateTime(2026, 3, 30, 0, 10)),
      'yesterday',
    );
  });

  test('a later date than now reads as a short date', () {
    expect(relativeDate(DateTime(2026, 11, 14), now), '14 Nov');
  });

  test('utc timestamps are read in local time', () {
    final local = DateTime(2026, 11, 13, 8);
    expect(relativeDate(local.toUtc(), now), 'today');
  });
}
