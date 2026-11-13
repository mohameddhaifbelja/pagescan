import 'package:flutter_test/flutter_test.dart';
import 'package:pagescan/core/model/page_size_choice.dart';
import 'package:pagescan/core/model/scan_document.dart';
import 'package:pagescan/store/document_search.dart';

ScanDocument _doc(String name) => ScanDocument(
  id: name,
  name: name,
  createdAt: DateTime.utc(2026),
  updatedAt: DateTime.utc(2026),
  pageSize: const AutoPageSize(),
);

void main() {
  final docs = [_doc('Tax Return 2026'), _doc('Receipts'), _doc('old tax')];

  List<String> names(String query) => [
    for (final d in searchDocuments(docs, query)) d.name,
  ];

  test('matches a case-insensitive substring and keeps order', () {
    expect(names('TAX'), ['Tax Return 2026', 'old tax']);
    expect(names('eipt'), ['Receipts']);
  });

  test('an empty or blank query matches everything', () {
    expect(names(''), hasLength(3));
    expect(names('  '), hasLength(3));
  });

  test('surrounding spaces in the query are ignored', () {
    expect(names(' receipts '), ['Receipts']);
  });

  test('no match returns an empty list', () {
    expect(names('invoice'), isEmpty);
  });
}
