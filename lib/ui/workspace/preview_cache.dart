import 'dart:async';
import 'dart:io';

import '../../core/model/doc_page.dart';
import '../../core/model/scan_filter.dart';
import '../../core/page_flattener.dart';

/// Filtered, turned page previews on disk, keyed by page id, flat file, filter and turns; [directory] must be a cache directory.
class PreviewCache {
  PreviewCache({required this.flattener, required this.directory});

  final PageFlattener flattener;
  final Directory directory;

  /// A page shows up to 600 dp wide, about 1600 px on a phone; renders this small read the flattener's kept 1600 px copy.
  static const maxDimension = 1600;

  final _inFlight = <String, Future<File>>{};
  Future<void> _queue = Future.value();

  /// The preview of [page] as it is now, or null until [render] made it; throws when the flat file is missing.
  File? cached(DocPage page) {
    if (_isFlat(page)) return _flat(page);
    final file = File(_pathOf(page));
    return file.existsSync() ? file : null;
  }

  /// Renders [page]'s preview unless it is current; renders run one at a time.
  Future<File> render(DocPage page) {
    final current = cached(page);
    if (current != null) return Future.value(current);
    final path = _pathOf(page);
    return _inFlight[path] ??= _enqueue(page, path).whenComplete(() {
      _inFlight.remove(path);
    });
  }

  /// Deletes every preview of page [pageId].
  void forget(String pageId) {
    final folder = Directory('${directory.path}/$pageId');
    if (folder.existsSync()) folder.deleteSync(recursive: true);
  }

  Future<File> _enqueue(DocPage page, String path) {
    final run = _queue.then((_) => _render(page, path));
    _queue = run.then<void>((_) {}, onError: (Object _) {});
    return run;
  }

  Future<File> _render(DocPage page, String path) async {
    final file = File(path)..parent.createSync(recursive: true);
    final part = path.replaceFirst(RegExp(r'\.jpg$'), '.part.jpg');
    await flattener.render(
      flatPath: page.flatPath,
      filter: page.filter,
      quarterTurns: page.quarterTurns,
      outputPath: part,
      maxDimension: maxDimension,
    );
    File(part).renameSync(path);
    final source = _sourceOf(path);
    for (final other in file.parent.listSync()) {
      if (other.path.endsWith('.jpg') && _sourceOf(other.path) != source) {
        other.deleteSync();
      }
    }
    return file;
  }

  static bool _isFlat(DocPage page) =>
      page.filter == ScanFilter.original && page.quarterTurns == 0;

  static File _flat(DocPage page) {
    final flat = File(page.flatPath);
    if (!flat.existsSync()) {
      throw FileSystemException('The flat page image is missing', flat.path);
    }
    return flat;
  }

  /// The flat file name, preview size and modification time a preview was made from.
  static String _sourceOf(String path) {
    final parts = File(path).uri.pathSegments.last.split('_');
    return [
      ...parts.sublist(0, parts.length - 3),
      parts.last.split('.').first,
    ].join('_');
  }

  String _pathOf(DocPage page) {
    final flat = File(page.flatPath);
    final name = flat.uri.pathSegments.last.split('.').first;
    final modified = flat.lastModifiedSync().microsecondsSinceEpoch;
    return '${directory.path}/${page.id}/${name}_${maxDimension}_'
        '${page.filter.name}_${page.quarterTurns}_$modified.jpg';
  }
}
