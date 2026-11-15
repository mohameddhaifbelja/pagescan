import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';

import '../core/model/page_outline.dart';
import '../core/model/page_size_choice.dart';
import '../core/model/scan_document.dart';
import '../export/document_exporter.dart';
import '../export/export_exception.dart';
import '../ui/camera/camera_screen.dart';
import '../ui/camera/camera_controls.dart';
import '../ui/camera/photo_importer.dart';
import '../ui/export/export_done_screen.dart';
import '../ui/export/export_flow.dart';
import '../ui/export/review_export_screen.dart';
import '../ui/library/library_screen.dart';
import '../ui/workspace/page_tools.dart';
import '../ui/workspace/preview_cache.dart';
import '../ui/workspace/workspace_screen.dart';
import 'app_services.dart';
import 'discard_dialog.dart';
import 'originals.dart';
import 'error_text.dart';
import 'system_bars.dart';
import 'page_edit_page.dart';
import 'page_saver.dart';
import 'page_slot.dart';

/// Photos on their way into one place of a document, edited one after another.
class _Batch {
  _Batch(
    this.slot, {
    required this.pageSize,
    required this.pageNumber,
    required this.fromLibrary,
    this.redoOutline,
  });

  PageSlot slot;
  PageSizeChoice pageSize;

  /// The number the next page gets in its document.
  int pageNumber;

  /// Started from the library: ends on the new document's workspace.
  final bool fromLibrary;

  /// The stored outline when redoing corners on a stored photo.
  final PageOutline? redoOutline;
  final photos = <Photo>[];
  String? documentId;

  /// Shot in Many pages: leaving drops photos the user meant as pages, so it asks even for one.
  var manyPages = false;
}

/// Owns navigation: every screen callback lands here and pushes, replaces or pops exactly its own route.
class AppCoordinator {
  AppCoordinator(this.services)
    : _saver = PageSaver(
        store: services.store,
        flattener: services.flattener,
        clock: services.clock,
      );

  final AppServices services;
  final PageSaver _saver;
  final navigatorKey = GlobalKey<NavigatorState>();
  final messengerKey = GlobalKey<ScaffoldMessengerState>();

  NavigatorState get _nav => navigatorKey.currentState!;

  /// A workspace action or a gallery pick is under way; further taps are ignored.
  var _opening = false;

  late final _libraryPreviews = PreviewCache(
    flattener: services.flattener,
    directory: services.libraryPreviews,
  );

  Widget library() => LibraryScreen(
    store: services.store,
    previews: _libraryPreviews,
    clock: services.clock,
    onScan: () => _scan(_newScan(fromLibrary: true)),
    onImport: _import,
    onOpenDocument: (id) => _nav.push(_workspaceRoute(id)),
  );

  _Batch _newScan({required bool fromLibrary}) => _Batch(
    const NewDocument(),
    pageSize: const AutoPageSize(),
    pageNumber: 1,
    fromLibrary: fromLibrary,
  );

  /// One pick at a time, so a double tap opens one editor.
  Future<void> _import() async {
    if (_opening) return;
    _opening = true;
    final String? path;
    try {
      path = await services.importer.pickPhoto();
    } on PhotoImportError catch (e) {
      debugPrint('Import failed: ${describeError(e)}');
      return _tell('Could not import the photo.');
    } finally {
      _opening = false;
    }
    if (path == null) return;
    final batch = _newScan(fromLibrary: true)
      ..photos.add((path: path, owned: true));
    _nav.push(_editRoute(batch));
  }

  void _scan(_Batch batch) => _openCamera((photos, camera, manyPages) {
    batch
      ..photos.addAll(photos)
      ..manyPages = manyPages;
    _swap(camera, _editRoute(batch));
  });

  /// Pushes a camera; its photos go to [onDone], or are deleted when it closes or is popped without any handed over.
  void _openCamera(
    void Function(List<Photo>, Route<void> camera, bool manyPages) onDone,
  ) {
    final taken = <Photo>[];
    var handed = false;
    var mode = CaptureMode.single;
    // Any photo taken in Many pages makes the batch ask before dropping photos.
    var many = false;
    final camera = services.newCamera();
    late final Route<void> route;
    route = MaterialPageRoute(
      builder: (_) => withBars(
        onDarkScreen,
        CameraScreen(
          detector: services.detector,
          camera: camera,
          importer: services.importer,
          onCaptured: (path) {
            taken.add((path: path, owned: true));
            many |= mode == CaptureMode.multiple;
          },
          onImported: (path) {
            taken.add((path: path, owned: true));
            many |= mode == CaptureMode.multiple;
          },
          onDone: () {
            if (handed || !route.isActive) return;
            handed = true;
            taken.isEmpty ? _close(route) : onDone([...taken], route, many);
          },
          onClose: () => _close(route),
          confirmLeave: (photos) => confirmDiscard(_nav.context, photos),
          onModeChanged: (m) => mode = m,
        ),
      ),
    );
    _nav.push(route).whenComplete(() {
      if (!handed) _discard(taken);
    });
  }

  Route<void> _editRoute(_Batch batch) {
    final photo = batch.photos.first;
    late final Route<void> route;
    route = MaterialPageRoute(
      builder: (_) => withBars(
        onDarkScreen,
        PageEditPage(
          photoPath: photo.path,
          detector: services.detector,
          outline: photo.owned ? null : batch.redoOutline,
          pageSize: batch.pageSize,
          pageLabel: 'Adjust page ${batch.pageNumber}',
          onConfirm: (outline, pageSize) =>
              _confirm(batch, route, outline, pageSize),
          onRetake: () => _openCamera((photos, camera, many) {
            batch.manyPages |= many;
            _discard([batch.photos.first]);
            batch.photos.replaceRange(0, 1, photos);
            _nav.removeRoute(route);
            _swap(camera, _editRoute(batch));
          }),
          onBack: () => _leave(batch, route),
        ),
      ),
    );
    return route;
  }

  /// Back from an editor: photos shot as many pages, or several waiting, are only dropped once the user agrees.
  Future<void> _leave(_Batch batch, Route<void> route) async {
    final waiting = batch.photos.length;
    final ask = batch.manyPages || waiting > 1;
    if (ask && !await confirmDiscard(_nav.context, waiting)) return;
    _endBatch(batch, route);
  }

  Future<void> _confirm(
    _Batch batch,
    Route<void> route,
    PageOutline outline,
    PageSizeChoice pageSize,
  ) async {
    final next = await _saver.save(
      photo: batch.photos.first,
      outline: outline,
      pageSize: pageSize,
      slot: batch.slot,
    );
    batch
      ..photos.removeAt(0)
      ..slot = next
      ..pageSize = pageSize
      ..pageNumber = next.index + 2
      ..documentId = next.documentId;
    if (!route.isActive) return _discard(batch.photos);
    batch.photos.isEmpty
        ? _endBatch(batch, route)
        : _swap(route, _editRoute(batch));
  }

  /// Drops the photos still waiting and leaves [route]: to the new document's workspace when this batch made one.
  void _endBatch(_Batch batch, Route<void> route) {
    _discard(batch.photos);
    batch.photos.clear();
    final made = batch.documentId;
    if (batch.fromLibrary && made != null) {
      _swap(route, _workspaceRoute(made));
    } else {
      _close(route);
    }
  }

  Route<void> _workspaceRoute(String documentId) {
    late final Route<void> route;
    route = MaterialPageRoute(
      builder: (_) => WorkspaceScreen(
        store: services.store,
        flattener: services.flattener,
        previewDirectory: services.workspacePreviews,
        documentId: documentId,
        onBack: () => _close(route),
        onAddPage: (after) => _fromWorkspace(documentId, (doc) {
          _scan(
            _Batch(
              AfterPage(documentId, after),
              pageSize: doc.pageSize,
              pageNumber: after + 2,
              fromLibrary: false,
            ),
          );
        }),
        onRetake: (pageId) => _fromWorkspace(documentId, (doc) {
          _scan(_inPlace(doc, pageId));
        }),
        onRedoCorners: (pageId) => _fromWorkspace(documentId, (doc) {
          final page = doc.pages.where((p) => p.id == pageId).firstOrNull;
          final original = page?.originalPath;
          if (page == null || original == null) {
            return _tell(cornersUnavailable);
          }
          final batch = _inPlace(doc, pageId, redo: page.outline)
            ..photos.add((path: original, owned: false));
          _nav.push(_editRoute(batch));
        }),
        onReviewExport: () =>
            _fromWorkspace(documentId, (doc) => _nav.push(_reviewRoute(doc))),
      ),
    );
    unawaited(route.popped.then((_) => _left(documentId)));
    return route;
  }

  /// The person left document [documentId] for the library, so its original photos go.
  Future<void> _left(String documentId) async {
    try {
      await dropOriginals(services.store, documentId);
    } on FileSystemException catch (e) {
      debugPrint('Dropping original photos failed: ${describeError(e)}');
    } on StateError catch (e) {
      debugPrint('Dropping original photos failed: ${describeError(e)}');
    }
  }

  _Batch _inPlace(ScanDocument doc, String pageId, {PageOutline? redo}) =>
      _Batch(
        InPlaceOf(doc.id, pageId),
        pageSize: doc.pageSize,
        pageNumber: doc.pages.indexWhere((p) => p.id == pageId) + 1,
        fromLibrary: false,
        redoOutline: redo,
      );

  /// Runs [go] on the stored document, or says it is gone or unreadable; one at a time, so a double tap opens one screen.
  Future<void> _fromWorkspace(
    String documentId,
    void Function(ScanDocument) go,
  ) async {
    if (_opening) return;
    _opening = true;
    try {
      final doc = await services.store.get(documentId);
      doc == null ? _tell('This document is gone.') : go(doc);
    } on FileSystemException catch (e) {
      debugPrint('Reading a document failed: ${describeError(e)}');
      _tell('Could not open this document. Try again.');
    } finally {
      _opening = false;
    }
  }

  Route<void> _reviewRoute(ScanDocument doc) {
    late final Route<void> route;
    route = MaterialPageRoute(
      builder: (_) => ReviewExportScreen(
        document: doc,
        store: services.store,
        flattener: services.flattener,
        export: services.export,
        sharer: services.sharer,
        saver: services.saver,
        previewDirectory: services.exportPreviews,
        onBack: () => _close(route),
        onDone: (done) => _swap(route, _doneRoute(done)),
      ),
    );
    return route;
  }

  Route<void> _doneRoute(ExportDone done) => MaterialPageRoute(
    builder: (_) => ExportDoneScreen(
      files: done.files,
      fileName: done.fileName,
      destination: done.destination,
      onShareAgain: () => _shareAgain(done.files),
      onScanAnother: () {
        _nav.popUntil((r) => r.isFirst);
        _scan(_newScan(fromLibrary: true));
      },
      onBackToScans: () => _nav.popUntil((r) => r.isFirst),
    ),
  );

  Future<void> _shareAgain(ExportedFiles files) async {
    try {
      await services.sharer.share(files);
    } on ExportException catch (e) {
      _tell(e.message);
    }
  }

  /// Pops [route] when it is on top, removes it when covered, and does nothing once it is gone.
  void _close(Route<void> route) {
    if (!route.isActive) return;
    route.isCurrent ? _nav.pop() : _nav.removeRoute(route);
  }

  /// Puts [next] where [route] is, unless [route] is already gone.
  void _swap(Route<void> route, Route<void> next) {
    if (!route.isActive) return;
    route.isCurrent
        ? _nav.pushReplacement(next)
        : _nav.replace(oldRoute: route, newRoute: next);
  }

  void _tell(String message) => messengerKey.currentState
    ?..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(message)));

  /// Deletes the app's own temp photos; stored photos are left alone.
  static void _discard(List<Photo> photos) {
    for (final photo in photos.where((p) => p.owned)) {
      try {
        File(photo.path).deleteSync();
      } on FileSystemException catch (e) {
        debugPrint('Dropped photo not deleted: ${describeError(e)}');
      }
    }
  }
}
