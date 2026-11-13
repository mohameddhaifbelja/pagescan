import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:pagescan/core/model/corners.dart';
import 'package:pagescan/core/model/doc_page.dart';
import 'package:pagescan/core/model/norm_point.dart';
import 'package:pagescan/core/model/page_outline.dart';
import 'package:pagescan/core/model/page_size.dart';
import 'package:pagescan/core/model/page_size_choice.dart';
import 'package:pagescan/core/model/scan_document.dart';
import 'package:pagescan/core/model/scan_filter.dart';

DocPage page(String id) => DocPage(
  id: id,
  originalPath: '/o/$id.jpg',
  flatPath: '/f/$id.jpg',
  outline: PageOutline(Corners.inset(), top: const [NormPoint(0.5, 0.05)]),
);

ScanDocument doc(String pageIds) => ScanDocument(
  id: 'd',
  name: 'Scan',
  createdAt: DateTime.utc(2026, 11, 13, 9),
  updatedAt: DateTime.utc(2026, 11, 13, 10),
  pageSize: const AutoPageSize(),
  pages: [for (final id in pageIds.split('')) page(id)],
);

String ids(ScanDocument d) => d.pages.map((p) => p.id).join();

void main() {
  group('DocPage', () {
    test('survives a JSON round-trip with and without its original', () {
      final edited = page(
        'a',
      ).copyWith(filter: ScanFilter.blackWhite, quarterTurns: 3);
      for (final p in [edited, edited.copyWith(clearOriginal: true)]) {
        final json = jsonDecode(jsonEncode(p.toJson()));
        expect(
          DocPage.fromJson(json as Map<String, Object?>).toJson(),
          p.toJson(),
        );
      }
    });

    test('rejects quarter turns outside 0..3', () {
      expect(() => page('a').copyWith(quarterTurns: 4), throwsArgumentError);
    });

    test('corners can be redone only while the original exists', () {
      expect(page('a').canRedoCorners, isTrue);
      expect(page('a').copyWith(clearOriginal: true).canRedoCorners, isFalse);
    });
  });

  group('ScanDocument', () {
    test('insertPageAfter inserts after an index, or first at -1', () {
      expect(ids(doc('ab').insertPageAfter(0, page('x'))), 'axb');
      expect(ids(doc('a').insertPageAfter(-1, page('x'))), 'xa');
      expect(ids(doc('').insertPageAfter(-1, page('x'))), 'x');
      expect(() => doc('a').insertPageAfter(1, page('x')), throwsRangeError);
    });

    test('insertPageAfter rejects a page id already in the document', () {
      expect(
        () => doc('ab').insertPageAfter(1, page('a')),
        throwsArgumentError,
      );
    });

    test('insertPageAfter reopens a finished document for a new photo', () {
      final finished = doc('a').finish();
      final reopened = finished.insertPageAfter(0, page('x'));
      expect(reopened.status, DocumentStatus.draft);
      expect(reopened.pages.last.originalPath, '/o/x.jpg');
      final flatOnly = page('y').copyWith(clearOriginal: true);
      expect(
        finished.insertPageAfter(0, flatOnly).status,
        DocumentStatus.finished,
      );
    });

    test('replacePage swaps the page with the same id in place', () {
      final retaken = page('b').copyWith(flatPath: '/f/b2.jpg');
      final d = doc('abc').replacePage(retaken);
      expect(d.pages[1].flatPath, '/f/b2.jpg');
      expect(ids(d), 'abc');
      expect(() => d.replacePage(page('z')), throwsArgumentError);
    });

    test('replacePage reopens a finished document for a new photo', () {
      final finished = doc('ab').finish();
      expect(finished.replacePage(page('b')).status, DocumentStatus.draft);
      final flatOnly = page('b').copyWith(clearOriginal: true);
      expect(finished.replacePage(flatOnly).status, DocumentStatus.finished);
    });

    test('removePage and movePage reorder by id and index', () {
      expect(ids(doc('abc').removePage('b')), 'ac');
      expect(ids(doc('abc').movePage(0, 2)), 'bca');
      expect(ids(doc('abc').movePage(2, 0)), 'cab');
      expect(() => doc('a').removePage('z'), throwsArgumentError);
    });

    test('rotations wrap around a full turn', () {
      final left = doc('a').rotatePageLeft('a');
      expect(left.pages.single.quarterTurns, 3);
      expect(left.rotatePageRight('a').pages.single.quarterTurns, 0);
    });

    test('rename, setFilter and setPageSize change one field', () {
      final d = doc('ab')
          .rename('Receipts')
          .setFilter('b', ScanFilter.enhance)
          .setPageSize(const FixedPageSize(A4()));
      expect(d.name, 'Receipts');
      expect(
        [for (final p in d.pages) p.filter],
        [ScanFilter.original, ScanFilter.enhance],
      );
      expect(d.pageSize, const FixedPageSize(A4()));
    });

    test('finish drops every original and keeps the flattened pages', () {
      final d = doc('ab').finish();
      expect(d.status, DocumentStatus.finished);
      expect(d.pages.map((p) => p.originalPath), everyElement(isNull));
      expect(d.pages.map((p) => p.flatPath), ['/f/a.jpg', '/f/b.jpg']);
    });

    test('survives a JSON round-trip', () {
      final d = doc('ab').finish().setPageSize(const FixedPageSize(Letter()));
      final json = jsonEncode(d.toJson());
      final decoded = ScanDocument.fromJson(
        jsonDecode(json) as Map<String, Object?>,
      );
      expect(jsonEncode(decoded.toJson()), json);
    });

    test('fromJson throws only FormatException on malformed input', () {
      Map<String, Object?> json() =>
          jsonDecode(jsonEncode(doc('ab').toJson())) as Map<String, Object?>;
      Map<String, Object?> firstPage(Map<String, Object?> d) =>
          (d['pages']! as List<Object?>).first! as Map<String, Object?>;
      Map<String, Object?> outline(Map<String, Object?> d) =>
          firstPage(d)['outline']! as Map<String, Object?>;
      final rows = <String, void Function(Map<String, Object?>)>{
        'truncated manifest': (d) =>
            d.removeWhere((k, _) => k != 'id' && k != 'name'),
        'missing id': (d) => d.remove('id'),
        'name not a string': (d) => d['name'] = 3,
        'bad date': (d) => d['createdAt'] = 'yesterday',
        'unknown status': (d) => d['status'] = 'lost',
        'unknown page size': (d) => d['pageSize'] = {'kind': 'a9'},
        'pages not a list': (d) => d['pages'] = 'ab',
        'page not a map': (d) => d['pages'] = [1],
        'unknown filter': (d) => firstPage(d)['filter'] = 'sepia',
        'quarter turns out of range': (d) => firstPage(d)['quarterTurns'] = 7,
        'three corners': (d) =>
            (outline(d)['corners']! as List<Object?>).removeLast(),
        'four points on a side': (d) => outline(d)['top'] = [
          for (var i = 1; i <= 4; i++) [i / 5, 0.1],
        ],
        'point not a pair': (d) => outline(d)['top'] = [
          [0.5],
        ],
      };
      for (final MapEntry(:key, :value) in rows.entries) {
        final bad = json();
        value(bad);
        expect(
          () => ScanDocument.fromJson(bad),
          throwsFormatException,
          reason: key,
        );
      }
    });
  });
}
