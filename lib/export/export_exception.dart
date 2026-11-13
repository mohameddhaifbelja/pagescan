/// Why an export, share or save did not finish; [message] is shown to the user.
sealed class ExportException implements Exception {
  const ExportException(this.message);

  final String message;

  @override
  String toString() => message;
}

class NoPagesToExportException extends ExportException {
  const NoPagesToExportException() : super('This document has no pages yet.');
}

class ExportCancelledException extends ExportException {
  const ExportCancelledException() : super('Export cancelled.');
}

/// Page [pageNumber] could not be turned into an export image; [cause] is for logs.
class PageRenderException extends ExportException {
  PageRenderException(this.pageNumber, this.cause)
    : super('Page $pageNumber could not be prepared.');

  final int pageNumber;
  final Object cause;
}

class ShareFailedException extends ExportException {
  const ShareFailedException() : super('The share sheet could not open.');
}

class SaveToDownloadsException extends ExportException {
  const SaveToDownloadsException(super.message);
}
