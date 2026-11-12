import 'dart:io';

import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../core/pdf_exporter.dart';
import '../session/scan_session.dart';
import 'jpeg_pdf_exporter.dart';
import 'pdf_export_exception.dart';

/// Writes the session's pages to a PDF in the app documents directory and shares it.
class PdfExportService {
  PdfExportService({
    required this.exporter,
    required this.documentsDirectory,
    required this.share,
  });

  /// Wired to the real exporter, path_provider and the Android share sheet.
  factory PdfExportService.platform() => PdfExportService(
    exporter: const JpegPdfExporter(),
    documentsDirectory: getApplicationDocumentsDirectory,
    share: _shareSheet,
  );

  final PdfExporter exporter;
  final Future<Directory> Function() documentsDirectory;
  final Future<void> Function(String pdfPath) share;

  /// Returns the written PDF's path; throws [PdfShareFailedException] if only sharing failed.
  Future<String> exportAndShare(
    ScanSession session, {
    required int jpegQuality,
    required String fileName,
  }) async {
    final pages = session.pages;
    final paths = [
      for (final (i, page) in pages.indexed)
        page.renderedPath ?? (throw PageNotRenderedException(i + 1)),
    ];
    final name = sanitizeFileName(fileName);
    final dir = await documentsDirectory();
    final outputPath = '${dir.path}/$name.pdf';
    if (File(outputPath).existsSync()) {
      throw PdfAlreadyExistsException('$name.pdf');
    }
    await exporter.export(
      pageImagePaths: paths,
      pageSize: session.pageSize,
      jpegQuality: jpegQuality,
      outputPath: outputPath,
    );
    try {
      await share(outputPath);
    } on Exception catch (e) {
      throw PdfShareFailedException(outputPath, e);
    }
    return outputPath;
  }
}

/// A file-system-safe base name without the .pdf extension.
String sanitizeFileName(String raw) {
  var name = raw
      .replaceAll(RegExp(r'[^\p{L}\p{M}\p{N} ._-]+', unicode: true), '_')
      .replaceFirst(RegExp(r'\.pdf\s*$', caseSensitive: false), '')
      .replaceAll(RegExp(r'^[ ._]+|[ ._]+$'), '');
  // 60 runes of at most 4 UTF-8 bytes each, plus .pdf, stays under the 255-byte limit.
  if (name.runes.length > 60) {
    name = String.fromCharCodes(name.runes.take(60)).trimRight();
  }
  if (name.isEmpty) throw InvalidFileNameException(raw);
  return name;
}

Future<void> _shareSheet(String pdfPath) async {
  await SharePlus.instance.share(
    ShareParams(files: [XFile(pdfPath, mimeType: 'application/pdf')]),
  );
}
