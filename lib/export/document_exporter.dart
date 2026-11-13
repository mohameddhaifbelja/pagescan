import 'dart:io';

import 'package:path_provider/path_provider.dart';

import '../core/model/doc_page.dart';
import '../core/model/scan_document.dart';
import '../core/page_flattener.dart';
import 'export_exception.dart';
import 'pdf_export_exception.dart';
import 'pdf_export_service.dart';
import 'pdf_layout.dart';

/// One PDF for the whole document, or one JPEG per page.
enum ExportFormat { pdf, images }

/// The files one export wrote, in page order.
typedef ExportedFiles = ({
  ExportFormat format,
  List<String> paths,
  int pageCount,
});

/// Lets the user stop an export between pages.
class ExportCancellation {
  bool _cancelled = false;

  bool get isCancelled => _cancelled;

  void cancel() => _cancelled = true;
}

/// Renders a document's pages with their filter and rotation and writes them as a PDF or as images.
class DocumentExporter {
  /// [workDirectory] and [outputDirectory] must be on one file system: finished files are renamed into place.
  DocumentExporter({
    required this.flattener,
    required this.workDirectory,
    required this.outputDirectory,
    this.writePdf = writeDocumentPdf,
  });

  /// Works and writes under the app cache, where the share sheet can read the files.
  static Future<DocumentExporter> inAppCache(PageFlattener flattener) async {
    final cache = await getApplicationCacheDirectory();
    return DocumentExporter(
      flattener: flattener,
      workDirectory: Directory('${cache.path}/export-work'),
      outputDirectory: Directory('${cache.path}/exports'),
    );
  }

  final PageFlattener flattener;
  final Directory workDirectory;
  final Directory outputDirectory;

  /// Writes the PDF; tests replace it to simulate a crash mid-write.
  final PdfWriter writePdf;

  /// Calls [onPage] before preparing each page; files of the same name are replaced only once complete.
  Future<ExportedFiles> export(
    ScanDocument document, {
    required String fileName,
    required ExportFormat format,
    void Function(int page, int pageCount)? onPage,
    ExportCancellation? cancellation,
  }) async {
    final pages = document.pages;
    if (pages.isEmpty) throw const NoPagesToExportException();
    final name = exportBaseName(fileName);
    await workDirectory.create(recursive: true);
    final run = await workDirectory.createTemp('run-');
    try {
      final rendered = <String>[];
      for (final (i, page) in pages.indexed) {
        _stopIfCancelled(cancellation);
        onPage?.call(i + 1, pages.length);
        rendered.add(await _render(page, i + 1, run));
      }
      _stopIfCancelled(cancellation);
      await outputDirectory.create(recursive: true);
      final paths = switch (format) {
        ExportFormat.pdf => [await _pdf(rendered, document, run, name)],
        ExportFormat.images => await _images(rendered, name),
      };
      return (format: format, paths: paths, pageCount: pages.length);
    } finally {
      await run.delete(recursive: true);
    }
  }

  Future<String> _render(DocPage page, int pageNumber, Directory run) async {
    final path = '${run.path}/page-$pageNumber.jpg';
    try {
      await flattener.render(
        flatPath: page.flatPath,
        filter: page.filter,
        quarterTurns: page.quarterTurns,
        outputPath: path,
      );
    } on Exception catch (e) {
      // Boundary guard: each PageFlattener implementation fails with its own exception types.
      throw PageRenderException(pageNumber, e);
    }
    return path;
  }

  Future<String> _pdf(
    List<String> rendered,
    ScanDocument document,
    Directory run,
    String name,
  ) async {
    final partial = '${run.path}/$name.pdf';
    await writePdf(rendered, document.pageSize, partial);
    return (await File(
      partial,
    ).rename('${outputDirectory.path}/$name.pdf')).path;
  }

  Future<List<String>> _images(List<String> rendered, String name) async => [
    for (final (i, path) in rendered.indexed)
      (await File(
        path,
      ).rename('${outputDirectory.path}/$name-${i + 1}.jpg')).path,
  ];
}

/// [raw] made file-system safe as v1 does, without extension; "Scan" when nothing usable is left.
String exportBaseName(String raw) {
  try {
    return sanitizeFileName(raw);
  } on InvalidFileNameException {
    return 'Scan';
  }
}

void _stopIfCancelled(ExportCancellation? cancellation) {
  if (cancellation?.isCancelled ?? false) {
    throw const ExportCancelledException();
  }
}
