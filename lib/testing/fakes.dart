import 'dart:async';

import '../core/document_store.dart';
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

  @override
  Stream<void> get changes => _changes.stream;

  @override
  Future<List<ScanDocument>> list() async =>
      _documents.values.toList()
        ..sort((a, b) => b.updatedAt.compareTo(a.updatedAt));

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
    final stamped = document.stampedAt(_clock());
    final kept = _files(stamped);
    final previous = _documents[document.id];
    if (previous != null) {
      deletedPaths.addAll(_files(previous).where((f) => !kept.contains(f)));
    }
    return _put(stamped);
  }

  @override
  Future<void> delete(String id) async {
    final removed = _documents.remove(id);
    if (removed != null) deletedPaths.addAll(_files(removed));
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

  static Set<String> _files(ScanDocument document) => {
    for (final p in document.pages) ...[?p.originalPath, p.flatPath],
  };
}

/// A [PageDetector] that returns [outline] for every photo and frame it is given.
class FakePageDetector implements PageDetector {
  FakePageDetector([this.outline]);

  PageOutline? outline;
  final detectedPaths = <String>[];
  final frames = <LumaFrame>[];

  @override
  Future<PageOutline?> detect(String imagePath) async {
    detectedPaths.add(imagePath);
    return outline;
  }

  @override
  Future<PageOutline?> detectFrame(LumaFrame frame) async {
    frames.add(frame);
    return outline;
  }
}

/// A [PageFlattener] that records its calls, writes no files, and reports [size] for every flatten.
class FakePageFlattener implements PageFlattener {
  FakePageFlattener([this.size = const PixelSize(1240, 1754)]);

  final PixelSize size;
  final flattened =
      <
        ({
          String sourcePath,
          PageOutline outline,
          PageSizeChoice pageSize,
          String outputPath,
        })
      >[];
  final rendered =
      <
        ({
          String flatPath,
          ScanFilter filter,
          int quarterTurns,
          String outputPath,
        })
      >[];

  @override
  Future<PixelSize> flatten({
    required String sourcePath,
    required PageOutline outline,
    required PageSizeChoice pageSize,
    required String outputPath,
  }) async {
    flattened.add((
      sourcePath: sourcePath,
      outline: outline,
      pageSize: pageSize,
      outputPath: outputPath,
    ));
    return size;
  }

  @override
  Future<void> render({
    required String flatPath,
    required ScanFilter filter,
    required int quarterTurns,
    required String outputPath,
  }) async {
    rendered.add((
      flatPath: flatPath,
      filter: filter,
      quarterTurns: quarterTurns,
      outputPath: outputPath,
    ));
  }
}
