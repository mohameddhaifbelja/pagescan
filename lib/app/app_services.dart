import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

import '../core/document_store.dart';
import '../core/page_detector.dart';
import '../core/page_flattener.dart';
import '../detect/opencv_page_detector.dart';
import '../export/document_exporter.dart';
import '../export/export_destinations.dart';
import '../flatten/image_page_flattener.dart';
import '../store/file_document_store.dart';
import '../ui/camera/photo_importer.dart';
import '../ui/camera/scan_camera.dart';
import '../ui/export/export_flow.dart';
import 'error_text.dart';

/// Everything the screens need from the device; tests pass fakes.
class AppServices {
  AppServices({
    required this.store,
    required this.detector,
    required this.flattener,
    required this.newCamera,
    required this.importer,
    required this.export,
    required this.sharer,
    required this.saver,
    required this.workspacePreviews,
    required this.exportPreviews,
    required this.libraryPreviews,
    this.clock = DateTime.now,
    this.tidyUp = _nothing,
  });

  /// The real app: documents under app support, previews and exports under the cache.
  static Future<AppServices> open() async {
    final support = await getApplicationSupportDirectory();
    final store = FileDocumentStore(Directory('${support.path}/documents'));
    await _tidy('Sweeping unused files', store.sweepOrphans());
    final cache = await getApplicationCacheDirectory();
    final workspacePreviews = Directory('${cache.path}/previews');
    final exportPreviews = Directory('${cache.path}/export-previews');
    final libraryPreviews = Directory('${cache.path}/library-previews');
    for (final folder in [workspacePreviews, exportPreviews, libraryPreviews]) {
      await folder.create(recursive: true);
    }
    const flattener = ImagePageFlattener();
    final exporter = await DocumentExporter.inAppCache(flattener);
    return AppServices(
      store: store,
      detector: const OpenCvPageDetector(),
      flattener: flattener,
      newCamera: PluginScanCamera.new,
      importer: GalleryPhotoImporter(),
      export: exporter.export,
      sharer: SheetFileSharer(),
      saver: const MediaStoreDownloadsSaver(),
      workspacePreviews: workspacePreviews,
      exportPreviews: exportPreviews,
      libraryPreviews: libraryPreviews,
      tidyUp: () async {
        await _tidy(
          'Deleting the first version\'s files',
          _deleteV1Leftovers(support),
        );
        await _tidy(
          'Clearing old library previews',
          _pruneLibraryPreviews(libraryPreviews, store),
        );
      },
    );
  }

  final DocumentStore store;
  final PageDetector detector;
  final PageFlattener flattener;

  /// A fresh camera for each camera screen.
  final ScanCamera Function() newCamera;
  final PhotoImporter importer;
  final ExportRun export;
  final FileSharer sharer;
  final DownloadsSaver saver;

  /// Existing cache folders: their previews are rebuilt when the system clears them.
  final Directory workspacePreviews;
  final Directory exportPreviews;
  final Directory libraryPreviews;
  final DateTime Function() clock;

  /// Housekeeping that can wait until the library shows; failures are logged.
  final Future<void> Function() tidyUp;
}

Future<void> _nothing() async {}

/// Housekeeping that may fail without stopping the app: the failure is logged.
Future<void> _tidy(String what, Future<void> work) async {
  try {
    await work;
  } on FileSystemException catch (e) {
    debugPrint('$what failed: ${describeError(e)}');
  }
}

/// Deletes preview folders under [previews] for pages that no longer lead a document; links, [previews] included, are never followed.
Future<void> _pruneLibraryPreviews(
  Directory previews,
  DocumentStore store,
) async {
  if (await FileSystemEntity.isLink(previews.path)) return;
  final leading = {
    for (final doc in await store.list())
      if (doc.pages.isNotEmpty) doc.pages.first.id,
  };
  FileSystemException? failure;
  await for (final entry in previews.list(followLinks: false)) {
    final name = entry.path.split('/').last;
    if (entry is! Directory || leading.contains(name)) continue;
    try {
      await entry.delete(recursive: true);
    } on FileSystemException catch (e) {
      failure = e;
    }
  }
  if (failure != null) {
    debugPrint(
      'Some old library previews could not be deleted: ${describeError(failure)}',
    );
  }
}

/// The first app kept photos and pages of an in-memory document here; nothing reads them any more.
Future<void> _deleteV1Leftovers(Directory support) async {
  for (final name in ['photos', 'pages']) {
    final folder = Directory('${support.path}/$name');
    if (await folder.exists()) await folder.delete(recursive: true);
  }
}
