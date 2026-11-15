import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' show Random;

import 'package:flutter/foundation.dart';

import '../core/document_store.dart';
import '../core/error_text.dart';
import '../core/model/page_size_choice.dart';
import '../core/model/scan_document.dart';
import '../core/page_flattener.dart';

/// A [DocumentStore] keeping one folder per document under [root]: `manifest.json` plus the page images.
class FileDocumentStore implements DocumentStore {
  FileDocumentStore(this.root, {DateTime Function()? clock})
    : _clock = clock ?? DateTime.now;

  final Directory root;
  final DateTime Function() _clock;
  final _random = Random.secure();
  final _changes = StreamController<void>.broadcast();
  final _queues = <String, Future<void>>{};

  /// Paths handed out by [newOriginalPath] and [newFlatPath] that no save has referred to and whose document is not deleted; the sweep spares them, and one never saved stays until restart.
  final _pending = <String>{};

  static const _manifest = 'manifest.json';
  static const _tempManifest = 'manifest.json.tmp';
  static final _idFormat = RegExp(r'^\d+-[0-9a-f]{8}$');

  @override
  Stream<void> get changes => _changes.stream;

  @override
  Future<List<ScanDocument>> list() async => (await load()).documents;

  /// Reads every manifest; one that fails to parse is counted, never thrown, and its files are left alone.
  @override
  Future<LibrarySnapshot> load() async {
    if (!await root.exists()) {
      return (documents: <ScanDocument>[], unreadable: 0);
    }
    final folders = await _documentFolders().toList();
    final read = await Future.wait([for (final f in folders) _read(f.path)]);
    final documents = [
      for (final r in read)
        if (r case _Parsed(:final document)) document,
    ]..sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
    return (
      documents: documents,
      unreadable: read.whereType<_Unreadable>().length,
    );
  }

  @override
  Future<ScanDocument?> get(String id) async {
    if (!_idFormat.hasMatch(id)) return null;
    return switch (await _read(_folder(id))) {
      _Parsed(:final document) => document,
      _ => null,
    };
  }

  @override
  Future<ScanDocument> create({required String name}) async {
    final now = _clock();
    final document = ScanDocument(
      id: '${now.microsecondsSinceEpoch}-${_token()}',
      name: name,
      createdAt: now,
      updatedAt: now,
      pageSize: const AutoPageSize(),
    );
    await _serially(document.id, () async {
      await Directory(_folder(document.id)).create(recursive: true);
      await _writeManifest(document);
    });
    _changes.add(null);
    return document;
  }

  @override
  Future<ScanDocument> save(ScanDocument document) async {
    final saved = await _serially(document.id, () async {
      final folder = _folder(document.id);
      final stored = switch (await _read(folder)) {
        _Parsed(:final document) => document,
        _Unreadable() => throw StateError('Unreadable manifest ${document.id}'),
        _Missing() => throw StateError('No stored document ${document.id}'),
      };
      if (!stored.updatedAt.isAtSameMomentAs(document.updatedAt)) {
        throw StateError('Stale save of ${document.id}; re-get and re-apply');
      }
      final stamped = document.stampedAt(_after(stored.updatedAt));
      await _writeManifest(stamped);
      final dropped = _ownNames(stored).difference(_ownNames(stamped));
      _pending.removeAll(_files(stamped));
      await Future.wait([
        for (final name in dropped) _deleteFile('$folder/$name'),
      ]);
      return stamped;
    });
    _changes.add(null);
    return saved;
  }

  @override
  Future<void> delete(String id) async {
    final folder = Directory(_folder(id));
    await _serially(id, () async {
      if (await folder.exists()) await folder.delete(recursive: true);
    });
    _pending.removeWhere((path) => path.startsWith('${folder.path}/'));
    _changes.add(null);
  }

  @override
  String newOriginalPath(String documentId) =>
      _handOut('${_folder(documentId)}/original-${_token()}.jpg');

  @override
  String newFlatPath(String documentId) =>
      _handOut('${_folder(documentId)}/flat-${_token()}.jpg');

  String _handOut(String path) {
    _pending.add(path);
    return path;
  }

  /// Deletes files no manifest references and folders without a manifest, sparing paths handed out but not yet saved; await it at start, before the library or camera can open. Returns the number of entries removed.
  Future<int> sweepOrphans() async {
    if (!await root.exists()) return 0;
    var removed = 0;
    await for (final folder in _documentFolders()) {
      removed += await _serially(_name(folder.path), () => _sweep(folder));
    }
    return removed;
  }

  /// The folders under [root] named like a document id; anything else in [root] is not the store's.
  Stream<Directory> _documentFolders() => root
      .list(followLinks: false)
      .where((e) => e is Directory && _idFormat.hasMatch(_name(e.path)))
      .cast<Directory>();

  Future<int> _sweep(Directory folder) async {
    switch (await _read(folder.path)) {
      case _Unreadable():
        return 0;
      case _Missing():
        await folder.delete(recursive: true);
        return 1;
      case _Parsed(:final document):
        final keep = {
          for (final name in _files(document).map(_name)) ...[
            name,
            '$name$flatPreviewSuffix',
          ],
          _manifest,
        };
        // List before reading pending names: a path handed out while listing is then spared.
        final entries = await folder.list(followLinks: false).toList();
        final writing = {
          for (final path in _pending)
            if (_name(File(path).parent.path) == document.id) _name(path),
        };
        var removed = 0;
        for (final entry in entries) {
          final name = _name(entry.path);
          if (keep.contains(name) ||
              writing.any((w) => name == w || name.startsWith('$w.'))) {
            continue;
          }
          await (entry is Link
              ? entry.delete()
              : entry.delete(recursive: true));
          removed++;
        }
        return removed;
    }
  }

  /// Runs [task] after every earlier task for document [id] has settled, so saves never interleave.
  Future<T> _serially<T>(String id, Future<T> Function() task) {
    final result = (_queues[id] ?? Future<void>.value()).then((_) => task());
    final settled = result.then<void>((_) {}, onError: (Object _) {});
    _queues[id] = settled;
    unawaited(
      settled.then((_) {
        if (identical(_queues[id], settled)) _queues.remove(id);
      }),
    );
    return result;
  }

  /// Writes to a temp file and renames it over the manifest, so a crash leaves the old or the new one.
  Future<void> _writeManifest(ScanDocument document) async {
    final folder = Directory(_folder(document.id));
    final temp = File(_path(folder, _tempManifest));
    await temp.writeAsString(jsonEncode(document.toJson()), flush: true);
    await temp.rename(_path(folder, _manifest));
  }

  Future<_ReadResult> _read(String folder) async {
    final List<int> bytes;
    try {
      bytes = await File('$folder/$_manifest').readAsBytes();
    } on PathNotFoundException {
      return const _Missing();
    } on FileSystemException catch (e) {
      debugPrint('A manifest could not be read: ${describeError(e)}');
      return const _Unreadable();
    }
    try {
      final json = jsonDecode(utf8.decode(bytes)) as Map<String, Object?>;
      final document = ScanDocument.fromJson(json);
      if (document.id != _name(folder)) return const _Unreadable();
      return _Parsed(document);
    } on FormatException {
      return const _Unreadable();
    } on TypeError {
      return const _Unreadable();
    } on ArgumentError {
      return const _Unreadable();
    }
  }

  /// Deletes a file the manifest already dropped; a failure is logged and left to [sweepOrphans], since the save has happened.
  static Future<void> _deleteFile(String path) async {
    try {
      await File(path).delete();
    } on PathNotFoundException {
      return;
    } on FileSystemException catch (e) {
      debugPrint('A dropped file was not deleted: ${describeError(e)}');
    }
  }

  /// The clock time, nudged past [previous] so every save gets a newer stamp and staleness stays detectable.
  DateTime _after(DateTime previous) {
    final now = _clock();
    return now.isAfter(previous)
        ? now
        : previous.add(const Duration(microseconds: 1));
  }

  /// The folder of document [id]; throws on an id `create` could not have made, so no path can escape [root].
  String _folder(String id) {
    if (!_idFormat.hasMatch(id)) throw ArgumentError.value(id, 'id');
    return '${root.path}/$id';
  }

  static String _name(String path) => path.substring(path.lastIndexOf('/') + 1);

  static String _path(Directory folder, String name) => '${folder.path}/$name';

  String _token() => _random.nextInt(1 << 32).toRadixString(16).padLeft(8, '0');

  /// Names of the files [document] references inside its own folder, independent of how [root] is spelled.
  static Set<String> _ownNames(ScanDocument document) => {
    for (final path in _files(document))
      if (_name(File(path).parent.path) == document.id) _name(path),
  };

  static Set<String> _files(ScanDocument document) => {
    for (final p in document.pages) ...[?p.originalPath, p.flatPath],
  };
}

sealed class _ReadResult {
  const _ReadResult();
}

class _Parsed extends _ReadResult {
  const _Parsed(this.document);

  final ScanDocument document;
}

class _Unreadable extends _ReadResult {
  const _Unreadable();
}

class _Missing extends _ReadResult {
  const _Missing();
}
