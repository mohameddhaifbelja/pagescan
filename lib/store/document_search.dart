import '../core/model/scan_document.dart';

/// The [documents] whose name contains [query], ignoring case and surrounding spaces, in their given order.
List<ScanDocument> searchDocuments(List<ScanDocument> documents, String query) {
  final needle = query.trim().toLowerCase();
  return [
    for (final d in documents)
      if (d.name.toLowerCase().contains(needle)) d,
  ];
}
