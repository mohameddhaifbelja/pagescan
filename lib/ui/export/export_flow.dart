import 'dart:io';

import 'package:flutter/foundation.dart';

import '../../core/document_store.dart';
import '../../core/model/page_size_choice.dart';
import '../../core/model/scan_document.dart';
import '../../export/document_exporter.dart';
import '../../export/export_destinations.dart';
import '../../export/export_exception.dart';
import 'export_done_screen.dart';

/// Runs one export; [DocumentExporter.export] is the production one.
typedef ExportRun =
    Future<ExportedFiles> Function(
      ScanDocument document, {
      required String fileName,
      required ExportFormat format,
      void Function(int page, int pageCount)? onPage,
      ExportCancellation? cancellation,
    });

/// What the done screen needs after a finished share or save.
typedef ExportDone = ({
  ExportedFiles files,
  String fileName,
  ExportDestination destination,
});

/// Where the review screen's export stands.
sealed class ExportPhase {
  const ExportPhase();
}

class ExportIdle extends ExportPhase {
  const ExportIdle();
}

/// [page] is 0 until the first page starts.
class ExportWorking extends ExportPhase {
  const ExportWorking(this.page, this.pageCount, this.cancellation);

  final int page;
  final int pageCount;
  final ExportCancellation cancellation;
}

/// The files are written and are being shared or saved; this step cannot be cancelled.
class ExportSending extends ExportPhase {
  const ExportSending(this.destination);

  final ExportDestination destination;
}

class ExportFailed extends ExportPhase {
  const ExportFailed(this.message, this.retry);

  final String message;
  final VoidCallback retry;
}

/// Exports, then shares or saves, tracking progress, cancel and failures for the review screen.
class ExportFlow extends ChangeNotifier {
  ExportFlow({
    required this.export,
    required this.sharer,
    required this.saver,
    required this.onDone,
  });

  final ExportRun export;
  final FileSharer sharer;
  final DownloadsSaver saver;

  /// Called after a save, or a share where the user picked an app.
  final ValueChanged<ExportDone> onDone;

  ExportPhase _phase = const ExportIdle();
  ExportPhase get phase => _phase;
  bool get busy => _phase is ExportWorking || _phase is ExportSending;

  Future<void> run(
    ScanDocument document, {
    required String fileName,
    required ExportFormat format,
    required ExportDestination destination,
  }) async {
    if (busy) return;
    final cancellation = ExportCancellation();
    void retry() => run(
      document,
      fileName: fileName,
      format: format,
      destination: destination,
    );
    _set(ExportWorking(0, document.pages.length, cancellation));
    try {
      final files = await export(
        document,
        fileName: fileName,
        format: format,
        onPage: (page, count) => _set(ExportWorking(page, count, cancellation)),
        cancellation: cancellation,
      );
      if (_disposed) return;
      if (cancellation.isCancelled) throw const ExportCancelledException();
      _set(ExportSending(destination));
      final finished = switch (destination) {
        ExportDestination.shared => await sharer.share(files),
        ExportDestination.downloads =>
          await saver.save(files).then((_) => true),
      };
      _set(const ExportIdle());
      if (finished && !_disposed) {
        onDone((
          files: files,
          fileName: exportBaseName(fileName),
          destination: destination,
        ));
      }
    } on ExportCancelledException {
      _set(const ExportIdle());
    } on ExportException catch (e) {
      _set(ExportFailed(e.message, retry));
    } on FileSystemException {
      _set(
        ExportFailed(
          'Could not write the file. Check there is free space and try again.',
          retry,
        ),
      );
    } on Exception catch (e) {
      // A plugin can throw an exception none of the cases above name; without this the screen stays on Sending.
      final why = '$e';
      debugPrint(
        'Export failed: ${why.length > 100 ? why.substring(0, 100) : why}',
      );
      _set(
        ExportFailed('Something went wrong while exporting. Try again.', retry),
      );
    } on Error catch (e, s) {
      _set(
        ExportFailed('Something went wrong while exporting. Try again.', retry),
      );
      Error.throwWithStackTrace(e, s);
    }
  }

  /// Shows a failure from outside the export, such as a page-size save; ignored while an export runs.
  void fail(String message, VoidCallback retry) {
    if (!busy) _set(ExportFailed(message, retry));
  }

  void dismissFailure() {
    if (_phase is ExportFailed) _set(const ExportIdle());
  }

  var _disposed = false;

  @override
  void dispose() {
    if (_phase case ExportWorking(:final cancellation)) cancellation.cancel();
    _disposed = true;
    super.dispose();
  }

  /// An export can finish after the screen has gone; its result is then dropped.
  void _set(ExportPhase phase) {
    if (_disposed) return;
    _phase = phase;
    notifyListeners();
  }
}

/// Saves [choice] onto [document]; a stale copy is re-read and the choice applied again, as the store contract asks.
Future<ScanDocument> savePageSize(
  DocumentStore store,
  ScanDocument document,
  PageSizeChoice choice,
) async {
  try {
    return await store.save(document.setPageSize(choice));
  } on StateError {
    final fresh = await store.get(document.id);
    if (fresh == null) rethrow;
    return store.save(fresh.setPageSize(choice));
  }
}
