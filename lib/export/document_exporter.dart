import 'dart:io';

import 'package:path_provider/path_provider.dart';

import '../core/model/doc_page.dart';
import '../core/model/page_size_choice.dart';
import '../core/model/scan_document.dart';
import '../core/page_flattener.dart';
import 'export_exception.dart';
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
      final written = switch (format) {
        ExportFormat.pdf => {
          await _pdf(rendered, document.pageSize, run, name): '$name.pdf',
        },
        ExportFormat.images => {
          for (final (i, path) in rendered.indexed) path: '$name-${i + 1}.jpg',
        },
      };
      _stopIfCancelled(cancellation);
      await outputDirectory.create(recursive: true);
      final paths = [
        for (final MapEntry(key: from, value: to) in written.entries)
          (await File(from).rename('${outputDirectory.path}/$to')).path,
      ];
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
    PageSizeChoice pageSize,
    Directory run,
    String name,
  ) async {
    final path = '${run.path}/$name.pdf';
    await writePdf(rendered, pageSize, path);
    return path;
  }
}

/// [raw] made file-system safe, without a typed .pdf or .jpg; "Scan" when nothing usable is left.
String exportBaseName(String raw) {
  final edges = RegExp(r'^[ ._]+|[ ._]+$');
  var name = raw
      .replaceAll(RegExp(r'[^\p{L}\p{M}\p{N} ._-]+', unicode: true), '_')
      .replaceFirst(RegExp(r'[ ._]+$'), '')
      .replaceFirst(RegExp(r'\.(pdf|jpe?g|png)$', caseSensitive: false), '');
  // 60 runes of at most 4 UTF-8 bytes each, plus "-NNN.jpg", stays under the 255-byte limit.
  if (name.runes.length > 60) name = String.fromCharCodes(name.runes.take(60));
  name = name.replaceAll(edges, '');
  final usable = RegExp(r'[\p{L}\p{N}]', unicode: true).hasMatch(name);
  return usable ? name : 'Scan';
}

void _stopIfCancelled(ExportCancellation? cancellation) {
  if (cancellation?.isCancelled ?? false) {
    throw const ExportCancelledException();
  }
}
