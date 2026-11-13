import 'dart:async';
import 'dart:io';

import '../../core/model/doc_page.dart';
import '../../core/page_flattener.dart';

/// Filtered, turned page previews on disk, keyed by page id, filter, turns and the flat file's modification time.
class PreviewCache {
  PreviewCache({required this.flattener, required this.directory});

  final PageFlattener flattener;
  final Directory directory;

  final _inFlight = <String, Future<File>>{};
  Future<void> _queue = Future.value();

  /// The preview of [page] as it is now, or null until [render] made it; throws when the flat file is missing.
  File? cached(DocPage page) {
    final file = File(_pathOf(page));
    return file.existsSync() ? file : null;
  }

  /// Renders [page]'s preview unless it is current; renders run one at a time.
  Future<File> render(DocPage page) {
    final path = _pathOf(page);
    final file = File(path);
    if (file.existsSync()) return Future.value(file);
    return _inFlight[path] ??= _enqueue(page, path).whenComplete(() {
      _inFlight.remove(path);
    });
  }

  Future<File> _enqueue(DocPage page, String path) {
    final run = _queue.then((_) => _render(page, path));
    _queue = run.then<void>((_) {}, onError: (Object _) {});
    return run;
  }

  Future<File> _render(DocPage page, String path) async {
    final file = File(path);
    if (file.existsSync()) return file;
    file.parent.createSync(recursive: true);
    final part = path.replaceFirst(RegExp(r'\.jpg$'), '.part.jpg');
    await flattener.render(
      flatPath: page.flatPath,
      filter: page.filter,
      quarterTurns: page.quarterTurns,
      outputPath: part,
    );
    File(part).renameSync(path);
    for (final stale in file.parent.listSync()) {
      if (stale.path != path) stale.deleteSync();
    }
    return file;
  }

  String _pathOf(DocPage page) {
    final modified = File(page.flatPath).lastModifiedSync();
    return '${directory.path}/${page.id}/${page.filter.name}_'
        '${page.quarterTurns}_${modified.microsecondsSinceEpoch}.jpg';
  }
}
