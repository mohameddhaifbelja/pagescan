import 'dart:io';

import 'package:flutter/foundation.dart';

import '../core/document_store.dart';
import '../core/model/doc_page.dart';
import '../core/model/page_outline.dart';
import '../core/model/page_size_choice.dart';
import '../core/model/scan_document.dart';
import '../core/page_flattener.dart';
import '../flatten/image_page_flattener.dart';
import 'error_text.dart';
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

  /// Puts [photo] flattened into [slot] and returns the slot right after it; on any failure the photo and the store are as before. An owned photo is deleted once its page is stored.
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
    String? copy;
    var keepFiles = false;
    try {
      await flattener.flatten(
        sourcePath: photo.path,
        outline: outline,
        pageSize: pageSize,
        outputPath: flat,
      );
      if (photo.owned) {
        copy = store.newOriginalPath(documentId);
        File(photo.path).copySync(copy);
      }
      final page = DocPage(
        id: flat.substring(flat.lastIndexOf('/') + 1).split('.').first,
        originalPath: copy ?? photo.path,
        flatPath: flat,
        outline: outline,
      );
      ScanDocument stored;
      try {
        stored = await _saveFresh(
          documentId,
          (d) => _place(d, slot, page, photo.owned).setPageSize(pageSize),
        );
      } on FileSystemException {
        final (known, doc) = await _readBack(documentId);
        keepFiles = !known;
        if (doc == null || !doc.pages.any((p) => p.flatPath == flat)) rethrow;
        stored = doc;
      }
      keepFiles = true;
      if (photo.owned) _deleteTemp(photo.path);
      return AfterPage(
        documentId,
        stored.pages.indexWhere((p) => p.flatPath == flat),
      );
    } finally {
      if (!keepFiles) {
        _deleteQuietly(flat);
        _deleteQuietly(ImagePageFlattener.previewPathFor(flat));
        if (copy != null) _deleteQuietly(copy);
        if (created) await store.delete(documentId);
      }
    }
  }

  /// The document after a save that failed on the disk; unknown when the store cannot be read, and its files then stay for the start-up sweep.
  Future<(bool known, ScanDocument? doc)> _readBack(String id) async {
    try {
      return (true, await store.get(id));
    } on Exception {
      return (false, null);
    }
  }

  /// A retake keeps the page's id and takes the document filter; redone corners keep everything but the flat image and outline.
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
                  filter: doc.filter,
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

void _deleteQuietly(String path) {
  try {
    File(path).deleteSync();
  } on PathNotFoundException {
    return;
  }
}

/// The page is stored, so a temp photo that cannot be deleted is only logged; the cache is cleared by the system.
void _deleteTemp(String path) {
  try {
    File(path).deleteSync();
  } on FileSystemException catch (e) {
    debugPrint('Could not delete a temp photo: ${describeError(e)}');
  }
}
