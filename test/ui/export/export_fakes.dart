import 'dart:async';

import 'package:pagescan/core/model/corners.dart';
import 'package:pagescan/core/model/doc_page.dart';
import 'package:pagescan/core/model/page_outline.dart';
import 'package:pagescan/core/model/page_size_choice.dart';
import 'package:pagescan/core/model/scan_document.dart';
import 'package:pagescan/export/document_exporter.dart';
import 'package:pagescan/export/export_destinations.dart';
import 'package:pagescan/testing/fakes.dart';

const exported = (
  format: ExportFormat.pdf,
  paths: ['/x/Rent.pdf'],
  pageCount: 3,
);

class FakeSharer implements FileSharer {
  bool picked = true;
  final shared = <ExportedFiles>[];

  /// Thrown by [share] when set.
  Exception? failure;

  /// When set, the sheet stays open until this completes.
  Completer<bool>? open;

  @override
  Future<bool> share(ExportedFiles files) async {
    if (failure case final f?) throw f;
    shared.add(files);
    return open?.future ?? picked;
  }
}

class FakeSaver implements DownloadsSaver {
  Exception? failure;
  final saved = <ExportedFiles>[];

  @override
  Future<void> save(ExportedFiles files) async {
    if (failure case final f?) throw f;
    saved.add(files);
  }
}

/// Throws [StateError] on its first save, as a store does for a stale copy.
class StaleOnceStore extends InMemoryDocumentStore {
  var saves = 0;

  @override
  Future<ScanDocument> save(ScanDocument document) {
    if (saves++ == 0) throw StateError('stale');
    return super.save(document);
  }
}

/// An export that records its calls and answers with [next].
class FakeExport {
  final calls =
      <
        ({
          String fileName,
          ExportFormat format,
          ExportCancellation? cancellation,
        })
      >[];
  Future<ExportedFiles> Function(void Function(int, int)? onPage) next =
      (_) async => exported;

  Future<ExportedFiles> call(
    ScanDocument document, {
    required String fileName,
    required ExportFormat format,
    void Function(int page, int pageCount)? onPage,
    ExportCancellation? cancellation,
  }) {
    calls.add((fileName: fileName, format: format, cancellation: cancellation));
    return next(onPage);
  }
}

ScanDocument documentOf(int pages) => ScanDocument(
  id: 'doc-0',
  name: 'Rent contract',
  createdAt: DateTime(2026),
  updatedAt: DateTime(2026),
  pageSize: const AutoPageSize(),
  pages: [
    for (var i = 0; i < pages; i++)
      DocPage(
        id: 'p$i',
        originalPath: null,
        flatPath: '/flat/$i.jpg',
        outline: PageOutline(Corners.inset()),
      ),
  ],
);
