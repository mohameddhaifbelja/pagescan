/// Why a PDF export could not run.
sealed class PdfExportException implements Exception {
  const PdfExportException(this.message);

  final String message;

  @override
  String toString() => message;
}

class NoPagesException extends PdfExportException {
  const NoPagesException() : super('There are no pages to export.');
}

class InvalidJpegQualityException extends PdfExportException {
  InvalidJpegQualityException(int quality)
    : super('JPEG quality must be 1-100, got $quality.');
}

class PageNotRenderedException extends PdfExportException {
  PageNotRenderedException(int pageNumber)
    : super('Page $pageNumber has not been rendered yet.');
}

class PageImageMissingException extends PdfExportException {
  PageImageMissingException(String path) : super('Page image not found: $path');
}

class PageImageUndecodableException extends PdfExportException {
  PageImageUndecodableException(String path)
    : super('Page image is not a readable JPEG: $path');
}

class InvalidFileNameException extends PdfExportException {
  InvalidFileNameException(String name)
    : super('"$name" is not a usable file name.');
}

class PdfAlreadyExistsException extends PdfExportException {
  PdfAlreadyExistsException(String fileName)
    : super('"$fileName" already exists. Pick another name.');
}

/// The PDF was written to [pdfPath]; only the share step failed.
class PdfShareFailedException extends PdfExportException {
  PdfShareFailedException(this.pdfPath, Exception cause)
    : super('Saved ${pdfPath.split('/').last}, but sharing failed: $cause');

  final String pdfPath;
}
