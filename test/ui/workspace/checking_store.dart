import 'dart:io';

import 'package:pagescan/core/document_store.dart';
import 'package:pagescan/core/model/scan_document.dart';
import 'package:pagescan/testing/fakes.dart';

/// An [InMemoryDocumentStore] that rejects stale saves like the real store, and can run [beforeSave] once to race a save.
class CheckingStore extends InMemoryDocumentStore {
  CheckingStore({super.clock});

  /// Runs once, before the next save's staleness check.
  Future<void> Function()? beforeSave;

  var staleSaves = 0;

  /// Thrown by the next save, as a full disk would.
  FileSystemException? failNextSave;

  @override
  Future<ScanDocument> save(ScanDocument document) async {
    final failure = failNextSave;
    failNextSave = null;
    if (failure != null) throw failure;
    final race = beforeSave;
    beforeSave = null;
    await race?.call();
    final stored = await get(document.id);
    if (stored == null || stored.updatedAt != document.updatedAt) {
      staleSaves++;
      throw StateError('stale save of ${document.id}');
    }
    return super.save(document);
  }

  /// Puts [document] in the store as it is, for test setup.
  Future<ScanDocument> seed(ScanDocument document) async {
    final created = await create(name: document.name);
    return super.save(
      ScanDocument(
        id: created.id,
        name: document.name,
        createdAt: created.createdAt,
        updatedAt: created.updatedAt,
        pageSize: document.pageSize,
        status: document.status,
        pages: document.pages,
      ),
    );
  }
}

/// Applies [edit] to the stored document [id] and saves it, as another screen would.
Future<ScanDocument> writeBehind(
  DocumentStore store,
  String id,
  ScanDocument Function(ScanDocument) edit,
) async => store.save(edit((await store.get(id))!));
