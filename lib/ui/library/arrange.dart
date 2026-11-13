import '../../core/model/scan_document.dart';
import '../../store/document_search.dart';

/// The draft offered on the continue card, if any, and the documents listed below it.
typedef Arrangement = ({ScanDocument? draft, List<ScanDocument> listed});

/// Picks the latest draft of [documents] (newest first) to continue unless the user is searching, and lists the rest whose name contains [query], ignoring case.
Arrangement arrange(
  List<ScanDocument> documents, {
  required String query,
  required bool searching,
}) {
  final draft = searching || query.trim().isNotEmpty
      ? null
      : documents.where((d) => d.status == DocumentStatus.draft).firstOrNull;
  return (
    draft: draft,
    listed: searchDocuments([
      for (final d in documents)
        if (d != draft) d,
    ], query),
  );
}
