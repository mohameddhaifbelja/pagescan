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

    test('replacePage swaps the page with the same id in place', () {
      final retaken = page('b').copyWith(flatPath: '/f/b2.jpg');
      final d = doc('abc').replacePage(retaken);
      expect(d.pages[1].flatPath, '/f/b2.jpg');
      expect(ids(d), 'abc');
      expect(() => d.replacePage(page('z')), throwsArgumentError);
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

    test('rename and setPageSize change one field', () {
      final d = doc(
        'ab',
      ).rename('Receipts').setPageSize(const FixedPageSize(A4()));
      expect(d.name, 'Receipts');
      expect(d.pageSize, const FixedPageSize(A4()));
    });

    test('setFilter sets the filter of the document and every page', () {
      final d = doc('abc').setFilter(ScanFilter.blackWhite);
      expect(d.filter, ScanFilter.blackWhite);
      expect(d.pages.map((p) => p.filter), everyElement(ScanFilter.blackWhite));
    });

    test('a page added later takes the document filter', () {
      final d = doc('ab').setFilter(ScanFilter.grayscale);
      final added = d.insertPageAfter(0, page('x')).pages[1];
      expect(added.filter, ScanFilter.grayscale);
      final first = doc('').setFilter(ScanFilter.enhance);
      expect(
        first.insertPageAfter(-1, page('x')).pages.single.filter,
        ScanFilter.enhance,
      );
    });

    test('an old manifest with a filter per page keeps each page filter', () {
      final mixed = doc(
        'abc',
      ).replacePage(page('b').copyWith(filter: ScanFilter.blackWhite));
      final old = mixed.toJson()..remove('filter');
      final decoded = ScanDocument.fromJson(
        jsonDecode(jsonEncode(old)) as Map<String, Object?>,
      );
      expect(decoded.pages.map((p) => p.filter), [
        ScanFilter.original,
        ScanFilter.blackWhite,
        ScanFilter.original,
      ]);
      expect(decoded.filter, ScanFilter.original);
      final gray = decoded.setFilter(ScanFilter.grayscale);
      expect(
        gray.pages.map((p) => p.filter),
        everyElement(ScanFilter.grayscale),
      );
    });

    test(
      'dropOriginals drops every original and keeps the flattened pages',
      () {
        final d = doc('ab').dropOriginals();
        expect(d.pages.map((p) => p.originalPath), everyElement(isNull));
        expect(d.pages.map((p) => p.flatPath), ['/f/a.jpg', '/f/b.jpg']);
      },
    );

    test('survives a JSON round-trip, with no pages too', () {
      for (final ids in ['ab', '']) {
        final d = doc(ids)
            .dropOriginals()
            .setPageSize(const FixedPageSize(Letter()))
            .setFilter(ScanFilter.enhance);
        final json = jsonEncode(d.toJson());
        final decoded = ScanDocument.fromJson(
          jsonDecode(json) as Map<String, Object?>,
        );
        expect(jsonEncode(decoded.toJson()), json);
        expect(decoded.filter, ScanFilter.enhance);
        expect(d.toJson().containsKey('status'), isFalse);
      }
    });

    test('reads a manifest written with the old status field', () {
      for (final status in ['draft', 'finished']) {
        final old = {...doc('ab').toJson(), 'status': status};
        final decoded = ScanDocument.fromJson(
          jsonDecode(jsonEncode(old)) as Map<String, Object?>,
        );
        expect(decoded.toJson(), doc('ab').toJson());
      }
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
        'unknown page size': (d) => d['pageSize'] = {'kind': 'a9'},
        'pages not a list': (d) => d['pages'] = 'ab',
        'page not a map': (d) => d['pages'] = [1],
        'unknown filter': (d) => firstPage(d)['filter'] = 'sepia',
        'unknown document filter': (d) => d['filter'] = 'sepia',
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
