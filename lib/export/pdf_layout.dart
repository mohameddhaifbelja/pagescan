import 'dart:io';
import 'dart:isolate';
import 'dart:math' as math;

import 'package:pdf/pdf.dart';

import '../core/model/page_size.dart';
import '../core/model/page_size_choice.dart';
import 'export_exception.dart';

/// The long side of an Auto page: the A4 long side, in points.
final double autoLongSidePt = const A4().heightMm * PdfPageFormat.mm;

/// A PDF page's size and where its image sits on it, in points.
typedef PagePlacement = ({
  double pageWidth,
  double pageHeight,
  double x,
  double y,
  double width,
  double height,
});

/// Auto pages take the image's proportions with the long side [autoLongSidePt]; fixed sizes turn to match the image and fit it centred.
PagePlacement placeOnPage(
  PageSizeChoice choice,
  int imageWidth,
  int imageHeight,
) {
  final landscape = imageWidth > imageHeight;
  final (pageWidth, pageHeight) = switch (choice) {
    AutoPageSize() =>
      landscape
          ? (autoLongSidePt, autoLongSidePt * imageHeight / imageWidth)
          : (autoLongSidePt * imageWidth / imageHeight, autoLongSidePt),
    FixedPageSize(:final size) => _oriented(size, landscape),
  };
  final scale = math.min(pageWidth / imageWidth, pageHeight / imageHeight);
  final width = imageWidth * scale;
  final height = imageHeight * scale;
  return (
    pageWidth: pageWidth,
    pageHeight: pageHeight,
    x: (pageWidth - width) / 2,
    y: (pageHeight - height) / 2,
    width: width,
    height: height,
  );
}

(double, double) _oriented(PageSize size, bool landscape) {
  final a = size.widthMm * PdfPageFormat.mm;
  final b = size.heightMm * PdfPageFormat.mm;
  final (short, long) = a < b ? (a, b) : (b, a);
  return landscape ? (long, short) : (short, long);
}

/// Writes one PDF page per JPEG path, sized by the choice, to the output path.
typedef PdfWriter =
    Future<void> Function(
      List<String> jpegPaths,
      PageSizeChoice pageSize,
      String outputPath,
    );

/// Writes one page per JPEG in [jpegPaths], embedded without re-encoding, to [outputPath] on a background isolate.
Future<void> writeDocumentPdf(
  List<String> jpegPaths,
  PageSizeChoice pageSize,
  String outputPath,
) => Isolate.run(() async {
  final doc = PdfDocument(compress: false);
  for (final (i, path) in jpegPaths.indexed) {
    final image = _embed(doc, path, i + 1);
    final p = placeOnPage(pageSize, image.width, image.height);
    PdfPage(
      doc,
      pageFormat: PdfPageFormat(p.pageWidth, p.pageHeight),
    ).getGraphics().drawImage(image, p.x, p.y, p.width, p.height);
  }
  await File(outputPath).writeAsBytes(await doc.save(), flush: true);
});

/// The pdf package throws a String or a RangeError when it finds no JPEG frame header.
PdfImage _embed(PdfDocument doc, String path, int pageNumber) {
  final bytes = File(path).readAsBytesSync();
  try {
    return PdfImage.jpeg(doc, image: bytes);
  } on String catch (e) {
    throw PageRenderException(pageNumber, e);
  } on RangeError catch (e) {
    throw PageRenderException(pageNumber, e);
  }
}
