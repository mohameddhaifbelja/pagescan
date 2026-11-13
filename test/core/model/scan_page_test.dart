import 'package:flutter_test/flutter_test.dart';
import 'package:pagescan/core/model/corners.dart';
import 'package:pagescan/core/model/scan_filter.dart';
import 'package:pagescan/core/model/scan_page.dart';

void main() {
  final page = ScanPage(
    id: 'p1',
    sourcePath: '/tmp/p1.jpg',
    corners: Corners.inset(),
    filter: ScanFilter.original,
  );

  test('a new page has no rendered output', () {
    expect(page.renderedPath, isNull);
  });

  test('copyWith replaces only the given fields', () {
    final updated = page.copyWith(
      filter: ScanFilter.blackWhite,
      renderedPath: '/tmp/p1.out.jpg',
    );

    expect(updated.id, 'p1');
    expect(updated.sourcePath, '/tmp/p1.jpg');
    expect(updated.corners, Corners.inset());
    expect(updated.filter, ScanFilter.blackWhite);
    expect(updated.renderedPath, '/tmp/p1.out.jpg');
  });

  test('copyWith keeps renderedPath when it is not given', () {
    final rendered = page.copyWith(renderedPath: '/tmp/r.jpg');

    expect(
      rendered.copyWith(filter: ScanFilter.grayscale).renderedPath,
      '/tmp/r.jpg',
    );
  });

  test('clearRendered drops a stale rendered output', () {
    final rendered = page.copyWith(renderedPath: '/tmp/r.jpg');

    expect(rendered.copyWith(clearRendered: true).renderedPath, isNull);
  });
}
