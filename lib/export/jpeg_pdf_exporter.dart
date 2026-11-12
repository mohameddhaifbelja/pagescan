import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:image/image.dart' as img;
import 'package:pdf/pdf.dart';

import '../core/model/page_size.dart';
import '../core/pdf_exporter.dart';
import 'pdf_export_exception.dart';

/// Embeds each page JPEG as a DCT stream, never as raw pixels, on a background isolate.
class JpegPdfExporter implements PdfExporter {
  const JpegPdfExporter();

  @override
  Future<void> export({
    required List<String> pageImagePaths,
    required PageSize pageSize,
    required int jpegQuality,
    required String outputPath,
  }) async {
    if (pageImagePaths.isEmpty) throw const NoPagesException();
    if (jpegQuality < 1 || jpegQuality > 100) {
      throw InvalidJpegQualityException(jpegQuality);
    }
    final paths = List.of(pageImagePaths);
    final width = pageSize.widthMm * PdfPageFormat.mm;
    final height = pageSize.heightMm * PdfPageFormat.mm;
    await Isolate.run(() async {
      final doc = PdfDocument(compress: false);
      for (final path in paths) {
        final jpeg = _embed(doc, path, _pageJpeg(path, jpegQuality));
        final page = PdfPage(doc, pageFormat: PdfPageFormat(width, height));
        page.getGraphics().drawImage(jpeg, 0, 0, width, height);
      }
      await File(outputPath).writeAsBytes(await doc.save(), flush: true);
    });
  }
}

/// The source bytes at quality 100, else a re-encode unless that would grow the page.
Uint8List _pageJpeg(String path, int quality) {
  final file = File(path);
  if (!file.existsSync()) throw PageImageMissingException(path);
  final bytes = file.readAsBytesSync();
  final n = bytes.length;
  if (n < 4 ||
      bytes[0] != 0xFF ||
      bytes[1] != 0xD8 ||
      bytes[n - 2] != 0xFF ||
      bytes[n - 1] != 0xD9) {
    throw PageImageUndecodableException(path);
  }
  if (quality == 100) return bytes;
  final img.Image? decoded;
  try {
    decoded = img.decodeJpg(bytes);
  } catch (_) {
    // Catch-all on one third-party decoder call: damaged bytes make it throw any Error.
    throw PageImageUndecodableException(path);
  }
  if (decoded == null) throw PageImageUndecodableException(path);
  final smaller = img.encodeJpg(decoded, quality: quality);
  return smaller.length < bytes.length ? smaller : bytes;
}

/// The pdf package throws a String or a RangeError when it finds no frame header.
PdfImage _embed(PdfDocument doc, String path, Uint8List jpeg) {
  try {
    return PdfImage.jpeg(doc, image: jpeg);
  } on String {
    throw PageImageUndecodableException(path);
  } on RangeError {
    throw PageImageUndecodableException(path);
  }
}
