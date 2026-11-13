import 'package:flutter_test/flutter_test.dart';
import 'package:pagescan/core/model/corners.dart';
import 'package:pagescan/core/model/page_size.dart';
import 'package:pagescan/core/model/scan_filter.dart';
import 'package:pagescan/core/model/scan_page.dart';
import 'package:pagescan/session/scan_session.dart';

ScanPage page(String id) => ScanPage(
  id: id,
  sourcePath: '/tmp/$id.jpg',
  corners: Corners.inset(),
  filter: ScanFilter.original,
);

List<String> ids(ScanSession s) => [for (final p in s.pages) p.id];

void main() {
  late ScanSession session;
  late int notifications;

  setUp(() {
    session = ScanSession();
    notifications = 0;
    session.addListener(() => notifications++);
  });

  test('starts empty at A4', () {
    expect(session.pages, isEmpty);
    expect(session.pageSize, const A4());
  });

  test('add appends and notifies', () {
    session
      ..add(page('a'))
      ..add(page('b'));

    expect(ids(session), ['a', 'b']);
    expect(notifications, 2);
  });

  test('add rejects a duplicate id', () {
    session.add(page('a'));

    expect(() => session.add(page('a')), throwsArgumentError);
  });

  test('pages cannot be mutated from outside', () {
    expect(() => session.pages.add(page('a')), throwsUnsupportedError);
  });

  test('update replaces the page with the same id in place', () {
    session
      ..add(page('a'))
      ..add(page('b'))
      ..update(page('a').copyWith(filter: ScanFilter.grayscale));

    expect(ids(session), ['a', 'b']);
    expect(session.pages.first.filter, ScanFilter.grayscale);
    expect(notifications, 3);
  });

  test('update throws for an unknown id', () {
    expect(() => session.update(page('x')), throwsArgumentError);
    expect(notifications, 0);
  });

  test('remove deletes by id', () {
    session
      ..add(page('a'))
      ..add(page('b'))
      ..remove('a');

    expect(ids(session), ['b']);
    expect(notifications, 3);
  });

  test('remove throws for an unknown id', () {
    expect(() => session.remove('x'), throwsArgumentError);
  });

  test('move reorders pages', () {
    session
      ..add(page('a'))
      ..add(page('b'))
      ..add(page('c'))
      ..move(0, 2);
    expect(ids(session), ['b', 'c', 'a']);

    session.move(2, 0);
    expect(ids(session), ['a', 'b', 'c']);
  });

  test('move throws for an index out of range', () {
    session
      ..add(page('a'))
      ..add(page('b'));

    expect(() => session.move(0, 2), throwsRangeError);
    expect(() => session.move(-1, 0), throwsRangeError);
    expect(ids(session), ['a', 'b']);
  });

  test('setPageSize notifies only on change', () {
    session.setPageSize(const Letter());
    session.setPageSize(const Letter());

    expect(session.pageSize, const Letter());
    expect(notifications, 1);
  });

  test('clear removes every page and notifies', () {
    session
      ..add(page('a'))
      ..clear();

    expect(session.pages, isEmpty);
    expect(notifications, 2);
  });
}
