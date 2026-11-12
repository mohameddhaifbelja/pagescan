import 'dart:io';

import 'package:flutter/foundation.dart';

import 'core/corner_detector.dart';
import 'core/model/corners.dart';
import 'core/model/page_size.dart';
import 'core/model/scan_filter.dart';
import 'core/model/scan_page.dart';
import 'core/page_warper.dart';
import 'imaging/corner_detector_impl.dart';
import 'imaging/image_page_warper.dart';
import 'session/scan_session.dart';
import 'ui/capture_camera.dart';

/// Pages are rendered at this resolution; the PDF page keeps its physical size.
const int renderDpi = 200;

/// Which screen the scan flow shows.
sealed class ScanStage {
  const ScanStage();
}

final class PagesStage extends ScanStage {
  const PagesStage();
}

final class CaptureStage extends ScanStage {
  const CaptureStage(this.camera);

  final CaptureCamera camera;
}

final class DetectingStage extends ScanStage {
  const DetectingStage();
}

final class CropStage extends ScanStage {
  const CropStage({
    required this.pageId,
    required this.photoPath,
    required this.corners,
  });

  final String pageId;
  final String photoPath;
  final Corners corners;
}

/// Drives capture, detection, crop and rendering into [session]; owns no widgets.
class ScanFlow extends ChangeNotifier {
  ScanFlow({
    required this.session,
    required this.detector,
    required this.warper,
    required this.newCamera,
    required this.storageDirectory,
  });

  final ScanSession session;
  final CornerDetector detector;
  final PageWarper warper;
  final CaptureCamera Function() newCamera;

  /// App-owned root; photos and rendered pages live in subdirectories.
  final Future<Directory> Function() storageDirectory;

  ScanStage _stage = const PagesStage();
  String? _progress;
  String? _notice;
  int _sequence = 0;

  ScanStage get stage => _stage;

  /// Non-null while work runs; the UI blocks input and shows it.
  String? get progress => _progress;

  /// Returns the pending user message once, then null.
  String? takeNotice() {
    final notice = _notice;
    _notice = null;
    return notice;
  }

  /// Deletes the photos and pages of an earlier run; call while the session is empty.
  Future<void> deleteLeftovers() async {
    try {
      final root = (await storageDirectory()).path;
      for (final name in ['photos', 'pages']) {
        final directory = Directory('$root/$name');
        if (await directory.exists()) await directory.delete(recursive: true);
      }
    } on FileSystemException catch (e) {
      // Leftovers only waste space; the app must still start.
      debugPrint('Could not delete leftovers: ${e.message}');
    }
  }

  void scan() {
    if (_progress != null) return;
    _show(CaptureStage(newCamera()));
  }

  /// Moves the plugin's photo into app storage and detects its corners.
  Future<void> captured(String cachePath) async {
    if (_stage is! CaptureStage || _progress != null) {
      await _deleteQuietly(cachePath);
      return;
    }
    final id = _newId();
    _progress = 'Finding the page';
    _show(const DetectingStage());
    String? photo;
    try {
      photo = '${(await _subdirectory('photos')).path}/$id.jpg';
      await _move(cachePath, photo);
      final corners = await _detect(photo);
      _stage = CropStage(pageId: id, photoPath: photo, corners: corners);
    } catch (e) {
      // UI boundary: the user must see any failure, then gets a fresh camera.
      _notice = 'Could not read the photo: $e';
      await _deleteQuietly(cachePath);
      await _deleteQuietly(photo);
      _stage = CaptureStage(newCamera());
    }
    _progress = null;
    notifyListeners();
  }

  /// Renders the cropped page, and every earlier page when [pageSize] changes.
  Future<void> confirm({
    required Corners corners,
    required PageSize pageSize,
    required ScanFilter filter,
  }) async {
    final stage = _stage;
    if (stage is! CropStage || _progress != null) return;
    final page = ScanPage(
      id: stage.pageId,
      sourcePath: stage.photoPath,
      corners: corners,
      filter: filter,
    );
    final earlier = pageSize == session.pageSize
        ? const <ScanPage>[]
        : session.pages;
    final rendered = await _renderAll([...earlier, page], pageSize);
    if (rendered == null) {
      _progress = null;
      notifyListeners();
      return;
    }
    // Commit before clearing progress: a listener may call cancel or retake.
    final stale = [for (final p in earlier) p.renderedPath];
    session.setPageSize(pageSize);
    rendered.take(earlier.length).forEach(session.update);
    session.add(rendered.last);
    _progress = null;
    _show(const PagesStage());
    for (final path in stale) {
      await _deleteQuietly(path);
    }
  }

  Future<void> retake() async {
    final stage = _stage;
    if (stage is! CropStage || _progress != null) return;
    _show(CaptureStage(newCamera()));
    await _deleteQuietly(stage.photoPath);
  }

  /// Back to the pages screen, dropping an uncropped photo.
  Future<void> cancel() async {
    final stage = _stage;
    if (_progress != null) return;
    _show(const PagesStage());
    if (stage is CropStage) await _deleteQuietly(stage.photoPath);
  }

  /// Deletes the files of a page that left the document, unless a page still uses them.
  Future<void> discard(ScanPage page) async {
    final inUse = {
      for (final p in session.pages) ...[p.sourcePath, p.renderedPath],
    };
    for (final path in [page.sourcePath, page.renderedPath]) {
      if (!inUse.contains(path)) await _deleteQuietly(path);
    }
  }

  /// All pages rendered at [size], or null after showing why one failed.
  Future<List<ScanPage>?> _renderAll(
    List<ScanPage> pages,
    PageSize size,
  ) async {
    final pixels = size.toPixels(renderDpi);
    final done = <ScanPage>[];
    try {
      for (final (i, page) in pages.indexed) {
        _progress = pages.length == 1
            ? 'Rendering the page'
            : 'Rendering page ${i + 1} of ${pages.length}';
        notifyListeners();
        done.add(page.copyWith(renderedPath: await _render(page, pixels)));
      }
      return done;
    } catch (e) {
      // UI boundary: nothing is committed, so the document stays as it was.
      _notice =
          'Could not render the page: ${e is WarpException ? e.message : e}';
      for (final page in done) {
        await _deleteQuietly(page.renderedPath);
      }
      return null;
    }
  }

  /// Warps to a temporary name and renames, so a crash never leaves half a page.
  Future<String> _render(ScanPage page, PixelSize pixels) async {
    final path = '${(await _subdirectory('pages')).path}/${_newId()}.jpg';
    final partial = File('$path.part');
    try {
      await warper.warp(
        sourcePath: page.sourcePath,
        corners: page.corners,
        output: pixels,
        filter: page.filter,
        outputPath: partial.path,
      );
      await partial.rename(path);
    } finally {
      if (await partial.exists()) await partial.delete();
    }
    return path;
  }

  Future<Corners> _detect(String photo) async {
    try {
      return await detector.detect(photo) ?? Corners.inset();
    } on CornerImageException {
      return Corners.inset();
    }
  }

  Future<Directory> _subdirectory(String name) async => Directory(
    '${(await storageDirectory()).path}/$name',
  ).create(recursive: true);

  String _newId() => '${DateTime.now().microsecondsSinceEpoch}-${_sequence++}';

  void _show(ScanStage stage) {
    _stage = stage;
    notifyListeners();
  }

  /// Renames, or copies and deletes when [from] is on another file system.
  static Future<void> _move(String from, String to) async {
    try {
      await File(from).rename(to);
    } on FileSystemException {
      await File(from).copy(to);
      await File(from).delete();
    }
  }

  /// A leftover file only wastes space, so a failed delete is logged, not shown.
  static Future<void> _deleteQuietly(String? path) async {
    if (path == null || !await File(path).exists()) return;
    try {
      await File(path).delete();
    } on FileSystemException catch (e) {
      debugPrint('Could not delete $path: ${e.message}');
    }
  }
}
