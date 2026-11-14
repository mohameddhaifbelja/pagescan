import 'dart:async';

import '../core/document_store.dart';
import '../core/model/doc_page.dart';
import '../core/model/page_outline.dart';
import '../core/model/page_size.dart';
import '../core/model/page_size_choice.dart';
import '../core/model/scan_document.dart';
import '../core/model/scan_filter.dart';
import '../core/page_detector.dart';
import '../core/page_flattener.dart';

/// A [DocumentStore] in memory that records file deletions in [deletedPaths] instead of touching disk.
class InMemoryDocumentStore implements DocumentStore {
  InMemoryDocumentStore({DateTime Function()? clock})
    : _clock = clock ?? DateTime.now;

  final DateTime Function() _clock;
  final _documents = <String, ScanDocument>{};
  final _changes = StreamController<void>.broadcast();
  var _nextId = 0;

  final deletedPaths = <String>[];

  /// What [load] reports as unreadable.
  var unreadable = 0;

  @override
  Stream<void> get changes => _changes.stream;

  @override
  Future<List<ScanDocument>> list() async =>
      _documents.values.toList()
        ..sort((a, b) => b.updatedAt.compareTo(a.updatedAt));

  @override
  Future<LibrarySnapshot> load() async =>
      (documents: await list(), unreadable: unreadable);

  @override
  Future<ScanDocument?> get(String id) async => _documents[id];

  @override
  Future<ScanDocument> create({required String name}) async {
    final now = _clock();
    return _put(
      ScanDocument(
        id: 'doc-${_nextId++}',
        name: name,
        createdAt: now,
        updatedAt: now,
        pageSize: const AutoPageSize(),
      ),
    );
  }

  @override
  Future<ScanDocument> save(ScanDocument document) async {
    final stored = _documents[document.id];
    if (stored == null) throw StateError('no document ${document.id}');
    if (!document.updatedAt.isAtSameMomentAs(stored.updatedAt)) {
      throw StateError('${document.id} is stale; get it and edit again');
    }
    final now = _clock();
    final stamped = document.stampedAt(
      now.isAfter(stored.updatedAt)
          ? now
          : stored.updatedAt.add(const Duration(microseconds: 1)),
    );
    _put(stamped);
    deletedPaths.addAll(_files(stored).difference(_files(stamped)));
    return stamped;
  }

  @override
  Future<void> delete(String id) async {
    deletedPaths.addAll(_files(_documents.remove(id)));
    _changes.add(null);
  }

  @override
  String newOriginalPath(String documentId) =>
      '/fake/$documentId/original-${_nextId++}.jpg';

  @override
  String newFlatPath(String documentId) =>
      '/fake/$documentId/flat-${_nextId++}.jpg';

  ScanDocument _put(ScanDocument document) {
    _documents[document.id] = document;
    _changes.add(null);
    return document;
  }

  static Set<String> _files(ScanDocument? document) => {
    for (final p in document?.pages ?? const <DocPage>[]) ...[
      ?p.originalPath,
      p.flatPath,
    ],
  };
}

/// A [PageDetector] that returns [outline] for every photo and frame, or throws [failure] for a photo when set; records each photo in [photos].
class FakePageDetector implements PageDetector {
  FakePageDetector([this.outline]);

  PageOutline? outline;
  Exception? failure;
  final photos = <String>[];

  @override
  Future<PageOutline?> detect(String imagePath) async {
    photos.add(imagePath);
    if (failure case final failure?) throw failure;
    return outline;
  }

  @override
  Future<PageOutline?> detectFrame(LumaFrame frame) async => outline;
}

/// One recorded [PageFlattener.flatten] call.
typedef FlattenCall = ({
  String sourcePath,
  PageOutline outline,
  PageSizeChoice pageSize,
  String outputPath,
});

/// One recorded [PageFlattener.render] call.
typedef RenderCall = ({
  String flatPath,
  ScanFilter filter,
  int quarterTurns,
  String outputPath,
  int? maxDimension,
});

/// A [PageFlattener] that writes no files, records its calls, and reports [size] for every flatten, or throws [failure] when set.
class FakePageFlattener implements PageFlattener {
  FakePageFlattener([this.size = const PixelSize(1240, 1754)]);

  final PixelSize size;
  Exception? failure;
  final flattens = <FlattenCall>[];
  final renders = <RenderCall>[];

  @override
  Future<PixelSize> flatten({
    required String sourcePath,
    required PageOutline outline,
    required PageSizeChoice pageSize,
    required String outputPath,
  }) async {
    flattens.add((
      sourcePath: sourcePath,
      outline: outline,
      pageSize: pageSize,
      outputPath: outputPath,
    ));
    if (!outline.isValid) {
      throw ArgumentError.value(outline, 'outline', 'is not valid');
    }
    if (failure case final failure?) throw failure;
    return size;
  }

  @override
  Future<void> render({
    required String flatPath,
    required ScanFilter filter,
    required int quarterTurns,
    required String outputPath,
    int? maxDimension,
  }) async => renders.add((
    flatPath: flatPath,
    filter: filter,
    quarterTurns: quarterTurns,
    outputPath: outputPath,
    maxDimension: maxDimension,
  ));
}
