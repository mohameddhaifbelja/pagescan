import 'dart:io';

import '../core/document_store.dart';
import '../core/model/doc_page.dart';
import '../core/model/page_outline.dart';
import '../core/model/page_size_choice.dart';
import '../core/model/scan_document.dart';
import '../core/page_flattener.dart';
import '../flatten/image_page_flattener.dart';
import 'page_slot.dart';

const _months = [
  'Jan',
  'Feb',
  'Mar',
  'Apr',
  'May',
  'Jun',
  'Jul',
  'Aug',
  'Sep',
  'Oct',
  'Nov',
  'Dec',
];

/// The name a new scan starts with, such as "Scan 13 Nov".
String scanName(DateTime day) => 'Scan ${day.day} ${_months[day.month - 1]}';

/// Flattens photos into the store, one page at a time.
class PageSaver {
  PageSaver({
    required this.store,
    required this.flattener,
    DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now;

  final DocumentStore store;
  final PageFlattener flattener;
  final DateTime Function() _clock;

  /// Puts [photo] flattened into [slot] and returns the slot right after it; on any failure the photo and the store are as before.
  Future<AfterPage> save({
    required Photo photo,
    required PageOutline outline,
    required PageSizeChoice pageSize,
    required PageSlot slot,
  }) async {
    final (documentId, created) = switch (slot) {
      NewDocument() => (
        (await store.create(name: scanName(_clock()))).id,
        true,
      ),
      AfterPage(:final documentId) ||
      InPlaceOf(:final documentId) => (documentId, false),
    };
    final flat = store.newFlatPath(documentId);
    String? moved;
    var saved = false;
    try {
      await flattener.flatten(
        sourcePath: photo.path,
        outline: outline,
        pageSize: pageSize,
        outputPath: flat,
      );
      if (photo.owned) {
        moved = store.newOriginalPath(documentId);
        _move(photo.path, moved);
      }
      final page = DocPage(
        id: flat.substring(flat.lastIndexOf('/') + 1).split('.').first,
        originalPath: moved ?? photo.path,
        flatPath: flat,
        outline: outline,
      );
      final stored = await _saveFresh(
        documentId,
        (d) => _place(d, slot, page, photo.owned).setPageSize(pageSize),
      );
      saved = true;
      return AfterPage(
        documentId,
        stored.pages.indexWhere((p) => p.flatPath == flat),
      );
    } finally {
      if (!saved) {
        _deleteQuietly(flat);
        _deleteQuietly(ImagePageFlattener.previewPathFor(flat));
        if (moved != null) _move(moved, photo.path);
        if (created) await store.delete(documentId);
      }
    }
  }

  /// A retake keeps the page's id and filter; redone corners keep everything but the flat image and outline.
  static ScanDocument _place(
    ScanDocument doc,
    PageSlot slot,
    DocPage page,
    bool newPhoto,
  ) {
    switch (slot) {
      case NewDocument():
        return doc.insertPageAfter(doc.pages.length - 1, page);
      case AfterPage(:final index):
        return doc.insertPageAfter(index.clamp(-1, doc.pages.length - 1), page);
      case InPlaceOf(:final pageId):
        final old = doc.pages.firstWhere((p) => p.id == pageId);
        return doc.replacePage(
          newPhoto
              ? DocPage(
                  id: old.id,
                  originalPath: page.originalPath,
                  flatPath: page.flatPath,
                  outline: page.outline,
                  filter: old.filter,
                )
              : old.copyWith(flatPath: page.flatPath, outline: page.outline),
        );
    }
  }

  /// Saves [edit] of the stored document; a stale copy is re-read and edited again once, as the store contract asks.
  Future<ScanDocument> _saveFresh(
    String id,
    ScanDocument Function(ScanDocument) edit,
  ) async {
    try {
      return await store.save(edit(await _stored(id)));
    } on StateError {
      return store.save(edit(await _stored(id)));
    }
  }

  Future<ScanDocument> _stored(String id) async =>
      await store.get(id) ?? (throw StateError('Document $id is gone'));
}

/// A rename within the app's storage; a copy where the folders sit on different file systems.
void _move(String from, String to) {
  try {
    File(from).renameSync(to);
  } on FileSystemException {
    File(from).copySync(to);
    File(from).deleteSync();
  }
}

void _deleteQuietly(String path) {
  try {
    File(path).deleteSync();
  } on PathNotFoundException {
    return;
  }
}
