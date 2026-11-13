import 'model/page_size.dart';

/// Writes one PDF page of [pageSize] per image, in order, to [outputPath].
abstract interface class PdfExporter {
  Future<void> export({
    required List<String> pageImagePaths,
    required PageSize pageSize,
    required int jpegQuality,
    required String outputPath,
  });
}
