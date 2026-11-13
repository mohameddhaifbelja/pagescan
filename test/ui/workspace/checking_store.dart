import 'dart:async';
import 'dart:io';

import 'package:pagescan/core/document_store.dart';
import 'package:pagescan/core/model/scan_document.dart';
import 'package:pagescan/testing/fakes.dart';

/// An [InMemoryDocumentStore] that counts stale saves, can run [beforeSave] once to race a save, and can reject every save.
class CheckingStore extends InMemoryDocumentStore {
  CheckingStore({super.clock});

  /// Runs once, before the next save.
  Future<void> Function()? beforeSave;

  /// While true, every save is rejected as stale.
  var staleEveryTime = false;

  var staleSaves = 0;

  /// The page ids of each document as last saved.
  final savedIds = <String, List<String>>{};

  /// Runs once, after the next successful save and before it returns.
  Future<void> Function()? afterSave;

  /// Thrown by the next save, as a full disk would.
  FileSystemException? failNextSave;

  /// Thrown by the next get, after any hold.
  FileSystemException? failNextGet;

  /// The next get reads the store at once but answers only when this completes.
  Completer<void>? holdNextGet;

  @override
  Future<ScanDocument?> get(String id) async {
    final failure = failNextGet;
    failNextGet = null;
    final hold = holdNextGet;
    holdNextGet = null;
    final document = await super.get(id);
    await hold?.future;
    if (failure != null) throw failure;
    return document;
  }

  @override
  Future<ScanDocument> save(ScanDocument document) async {
    final race = beforeSave;
    beforeSave = null;
    await race?.call();
    final failure = failNextSave;
    failNextSave = null;
    if (failure != null) throw failure;
    try {
      if (staleEveryTime) throw StateError('stale save of ${document.id}');
      final saved = _keep(await super.save(document));
      final after = afterSave;
      afterSave = null;
      await after?.call();
      return saved;
    } on StateError {
      staleSaves++;
      rethrow;
    }
  }

  /// Puts [document] in the store as it is, for test setup.
  Future<ScanDocument> seed(ScanDocument document) async {
    final created = await create(name: document.name);
    return _keep(
      await super.save(
        ScanDocument(
          id: created.id,
          name: document.name,
          createdAt: created.createdAt,
          updatedAt: created.updatedAt,
          pageSize: document.pageSize,
          status: document.status,
          pages: document.pages,
        ),
      ),
    );
  }

  ScanDocument _keep(ScanDocument saved) {
    savedIds[saved.id] = [for (final p in saved.pages) p.id];
    return saved;
  }
}

/// Applies [edit] to the stored document [id] and saves it, as another screen would.
Future<ScanDocument> writeBehind(
  DocumentStore store,
  String id,
  ScanDocument Function(ScanDocument) edit,
) async => store.save(edit((await store.get(id))!));
