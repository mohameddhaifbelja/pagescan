import '../../core/document_store.dart';
import '../../core/model/doc_page.dart';
import '../../core/model/scan_document.dart';

/// A change to a document, applied to whatever version the store holds.
typedef DocumentEdit = ScanDocument Function(ScanDocument document);

const _attempts = 3;

/// Applies [edit] to the stored document [id] and saves it, re-reading on a stale save; null when the document is gone; throws StateError after 3 stale tries.
Future<ScanDocument?> saveEdit(
  DocumentStore store,
  String id,
  DocumentEdit edit,
) async {
  for (var attempt = 1; ; attempt++) {
    final latest = await store.get(id);
    if (latest == null) return null;
    final edited = edit(latest);
    try {
      return await store.save(edited);
    } on StateError {
      if (attempt == _attempts) rethrow;
    }
  }
}

/// Wraps [edit] of page [pageId] so it leaves documents without that page alone.
DocumentEdit onPage(String pageId, DocumentEdit edit) =>
    (d) => d.pages.any((p) => p.id == pageId) ? edit(d) : d;

/// Moves page [pageId] in front of page [beforeId], or to the end when [beforeId] is null.
DocumentEdit moveBefore(String pageId, String? beforeId) => (d) {
  final from = d.pages.indexWhere((p) => p.id == pageId);
  final rest = [
    for (final p in d.pages)
      if (p.id != pageId) p.id,
  ];
  final to = beforeId == null ? rest.length : rest.indexOf(beforeId);
  return from == -1 || to == -1 ? d : d.movePage(from, to);
};

/// The page [pageId] of [document], or null.
DocPage? pageOf(ScanDocument document, String? pageId) {
  for (final p in document.pages) {
    if (p.id == pageId) return p;
  }
  return null;
}
