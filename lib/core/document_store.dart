import 'model/scan_document.dart';

/// Persists documents and owns the image files their pages reference.
abstract interface class DocumentStore {
  /// Every readable document, most recently updated first; one it cannot read is skipped and reported, never rewritten or deleted.
  Future<List<ScanDocument>> list();

  Future<ScanDocument?> get(String id);

  /// Persists a new empty draft with the auto page size.
  Future<ScanDocument> create({required String name});

  /// Persists [document] stamped with the save time and deletes every file the stored version referenced that [document] does not, so saving a finished document deletes its original photos.
  Future<ScanDocument> save(ScanDocument document);

  /// Deletes the document and every file its pages reference.
  Future<void> delete(String id);

  /// Fires after every create, save and delete.
  Stream<void> get changes;

  /// A fresh path to write a new original photo of document [documentId] to.
  String newOriginalPath(String documentId);

  /// A fresh path to write a new flattened page of document [documentId] to.
  String newFlatPath(String documentId);
}
