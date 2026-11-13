import 'model/scan_document.dart';

/// Persists documents and owns the image files their pages reference.
abstract interface class DocumentStore {
  /// Every readable document, most recently updated first; one it cannot read is skipped and reported, never rewritten or deleted.
  Future<List<ScanDocument>> list();

  Future<ScanDocument?> get(String id);

  /// Persists a new empty draft with the auto page size.
  Future<ScanDocument> create({required String name});

  /// Persists [document] stamped later than the stored version, then deletes every file only the stored version referenced (finishing deletes the originals); saves run one at a time and throw [StateError] for an unknown id or a stale [ScanDocument.updatedAt], so edit the returned copy or re-[get] and redo the edit.
  Future<ScanDocument> save(ScanDocument document);

  /// Deletes the document and its whole folder.
  Future<void> delete(String id);

  /// Fires after every create, save and delete.
  Stream<void> get changes;

  /// A fresh path in document [documentId]'s own folder to write a new original photo to.
  String newOriginalPath(String documentId);

  /// A fresh path in document [documentId]'s own folder to write a new flattened page to.
  String newFlatPath(String documentId);
}
