import 'doc_page.dart';
import 'page_size_choice.dart';
import 'scan_filter.dart';

/// A named, ordered set of pages; every operation returns a new document and leaves [updatedAt] to the store.
class ScanDocument {
  /// Without [filter], the document takes its first page's filter, as a manifest from before the document filter does.
  ScanDocument({
    required this.id,
    required this.name,
    required this.createdAt,
    required this.updatedAt,
    required this.pageSize,
    List<DocPage> pages = const [],
    ScanFilter? filter,
  }) : pages = List.unmodifiable(pages),
       filter = filter ?? pages.firstOrNull?.filter ?? ScanFilter.original;

  /// Parses what [toJson] wrote; any malformed input throws [FormatException].
  factory ScanDocument.fromJson(Map<String, Object?> json) {
    try {
      return ScanDocument._fromJson(json);
    } on TypeError catch (e) {
      throw FormatException('malformed document: $e');
    } on StateError catch (e) {
      throw FormatException('malformed document: $e');
    } on ArgumentError catch (e) {
      throw FormatException('malformed document: $e');
    }
  }

  factory ScanDocument._fromJson(Map<String, Object?> json) => ScanDocument(
    id: json['id'] as String,
    name: json['name'] as String,
    createdAt: DateTime.parse(json['createdAt'] as String),
    updatedAt: DateTime.parse(json['updatedAt'] as String),
    pageSize: PageSizeChoice.fromJson(json['pageSize'] as Map<String, Object?>),
    filter: switch (json['filter'] as String?) {
      final name? => ScanFilter.values.byName(name),
      null => null,
    },
    pages: [
      for (final p in json['pages'] as List<Object?>)
        DocPage.fromJson(p as Map<String, Object?>),
    ],
  );

  final String id;
  final String name;
  final DateTime createdAt;
  final DateTime updatedAt;
  final PageSizeChoice pageSize;
  final List<DocPage> pages;

  /// The filter of every page, and of pages added later; a document saved before it existed keeps its pages' own filters until the next [setFilter].
  final ScanFilter filter;

  /// Inserts [page] after [index] (-1 = first); page ids are unique per document, made by the caller (e.g. from the page's fresh flat file name), so a duplicate throws [ArgumentError].
  ScanDocument insertPageAfter(int index, DocPage page) {
    RangeError.checkValueInInterval(index, -1, pages.length - 1, 'index');
    if (pages.any((p) => p.id == page.id)) {
      throw ArgumentError.value(page.id, 'page.id', 'already in $id');
    }
    return _with(
      pages: [...pages]..insert(index + 1, page.copyWith(filter: filter)),
    );
  }

  /// Replaces the page with [page]'s id, keeping its position.
  ScanDocument replacePage(DocPage page) =>
      _with(pages: [...pages]..[_indexOf(page.id)] = page);

  ScanDocument removePage(String pageId) =>
      _with(pages: [...pages]..removeAt(_indexOf(pageId)));

  /// Moves the page at [from] so it ends up at [to].
  ScanDocument movePage(int from, int to) {
    final reordered = [...pages];
    final page = reordered.removeAt(from);
    RangeError.checkValueInInterval(to, 0, reordered.length, 'to');
    return _with(pages: reordered..insert(to, page));
  }

  ScanDocument rename(String name) => _with(name: name);

  /// Sets [updatedAt]; stores call this on save.
  ScanDocument stampedAt(DateTime updatedAt) => _with(updatedAt: updatedAt);

  ScanDocument setPageSize(PageSizeChoice pageSize) =>
      _with(pageSize: pageSize);

  ScanDocument rotatePageLeft(String pageId) => _rotate(pageId, 3);

  ScanDocument rotatePageRight(String pageId) => _rotate(pageId, 1);

  ScanDocument setFilter(ScanFilter filter) => _with(
    filter: filter,
    pages: [for (final p in pages) p.copyWith(filter: filter)],
  );

  /// Drops every original photo path; saving the result deletes the photos.
  ScanDocument dropOriginals() =>
      _with(pages: [for (final p in pages) p.copyWith(clearOriginal: true)]);

  Map<String, Object?> toJson() => {
    'id': id,
    'name': name,
    'createdAt': createdAt.toUtc().toIso8601String(),
    'updatedAt': updatedAt.toUtc().toIso8601String(),
    'pageSize': pageSize.toJson(),
    'filter': filter.name,
    'pages': [for (final p in pages) p.toJson()],
  };

  ScanDocument _rotate(String pageId, int turns) {
    final p = _page(pageId);
    return replacePage(p.copyWith(quarterTurns: (p.quarterTurns + turns) % 4));
  }

  DocPage _page(String pageId) => pages[_indexOf(pageId)];

  int _indexOf(String pageId) {
    final i = pages.indexWhere((p) => p.id == pageId);
    if (i == -1) throw ArgumentError.value(pageId, 'pageId', 'not in $id');
    return i;
  }

  ScanDocument _with({
    String? name,
    DateTime? updatedAt,
    PageSizeChoice? pageSize,
    List<DocPage>? pages,
    ScanFilter? filter,
  }) => ScanDocument(
    id: id,
    name: name ?? this.name,
    createdAt: createdAt,
    updatedAt: updatedAt ?? this.updatedAt,
    pageSize: pageSize ?? this.pageSize,
    pages: pages ?? this.pages,
    filter: filter ?? this.filter,
  );
}
