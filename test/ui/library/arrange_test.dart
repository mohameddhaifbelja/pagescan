import 'package:flutter_test/flutter_test.dart';
import 'package:pagescan/core/model/page_size_choice.dart';
import 'package:pagescan/core/model/scan_document.dart';
import 'package:pagescan/ui/library/arrange.dart';

ScanDocument doc(String name, {bool draft = false}) => ScanDocument(
  id: name,
  name: name,
  createdAt: DateTime(2026),
  updatedAt: DateTime(2026),
  pageSize: const AutoPageSize(),
  status: draft ? DocumentStatus.draft : DocumentStatus.finished,
);

List<String> names(List<ScanDocument> docs) => [for (final d in docs) d.name];

void main() {
  final rent = doc('Rent contract', draft: true);
  final payslip = doc('Payslip');
  final oldDraft = doc('Old draft', draft: true);
  final car = doc('Car insurance');
  final newestFirst = [rent, payslip, oldDraft, car];

  test('the newest draft is continued and the rest are listed in order', () {
    final shelf = arrange(newestFirst, query: '', searching: false);
    expect(shelf.draft, same(rent));
    expect(names(shelf.listed), ['Payslip', 'Old draft', 'Car insurance']);
  });

  test('without a draft every document is listed', () {
    final shelf = arrange([payslip, car], query: '', searching: false);
    expect(shelf.draft, isNull);
    expect(names(shelf.listed), ['Payslip', 'Car insurance']);
  });

  test('searching with an empty query lists every document, newest first', () {
    final shelf = arrange(newestFirst, query: '', searching: true);
    expect(shelf.draft, isNull);
    expect(names(shelf.listed), names(newestFirst));
  });

  test('a query matches a name substring ignoring case and outer spaces', () {
    final shelf = arrange(newestFirst, query: '  DRA  ', searching: false);
    expect(shelf.draft, isNull);
    expect(names(shelf.listed), ['Old draft']);
  });

  test('a query that matches nothing lists nothing', () {
    expect(arrange(newestFirst, query: 'zz', searching: true).listed, isEmpty);
  });
}
