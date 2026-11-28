import 'dart:io';

import 'package:flutter/foundation.dart';

import '../core/document_store.dart';
import '../core/error_text.dart';
import '../core/model/scan_document.dart';
import '../ui/workspace/document_edits.dart';

/// Drops the original photos of document [id] through the store's save, which deletes them; a document without any is not saved.
Future<void> dropOriginals(DocumentStore store, String id) async {
  final document = await store.get(id);
  if (document == null || !_hasOriginals(document)) return;
  await saveEdit(store, id, (d) => d.dropOriginals());
}

/// Drops the original photos still in any stored document, oldest first so the library order survives; one failing document does not stop the rest.
Future<void> dropLeftOriginals(DocumentStore store) async {
  for (final document in (await store.list()).reversed) {
    try {
      await dropOriginals(store, document.id);
    } on FileSystemException catch (e) {
      debugPrint('Dropping original photos failed: ${describeError(e)}');
    } on StateError catch (e) {
      debugPrint('Dropping original photos failed: ${describeError(e)}');
    }
  }
}

bool _hasOriginals(ScanDocument document) =>
    document.pages.any((p) => p.originalPath != null);
