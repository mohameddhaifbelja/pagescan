import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:image/image.dart' as img;
import 'package:pagescan/core/model/corners.dart';
import 'package:pagescan/core/model/page_outline.dart';
import 'package:pagescan/core/model/page_size.dart';
import 'package:pagescan/core/model/page_size_choice.dart';
import 'package:pagescan/core/model/scan_document.dart';
import 'package:pagescan/core/model/scan_filter.dart';
import 'package:pagescan/core/page_detector.dart';
import 'package:pagescan/core/page_flattener.dart';
import 'package:pagescan/flatten/image_page_flattener.dart';
import 'package:pagescan/flatten/raster_io.dart';
import 'package:pagescan/testing/fakes.dart';
import 'package:pagescan/ui/camera/photo_importer.dart';
import 'package:pagescan/ui/camera/scan_camera.dart';
import 'package:pagescan/ui/editor/outline_editor_screen.dart';

/// An [InMemoryDocumentStore] whose page paths are real files under [dir].
class TempStore extends InMemoryDocumentStore {
  TempStore(this.dir, {super.clock});

  final Directory dir;
  var _next = 0;

  /// This many next saves throw [StateError], as for a stale copy.
  var staleSaves = 0;

  /// The next save throws this before storing anything.
  FileSystemException? saveFailure;

  /// After [saveFailure] fires, the next get throws this.
  FileSystemException? readBackFailure;
  FileSystemException? _getFailure;

  @override
  Future<ScanDocument> save(ScanDocument document) {
    if (staleSaves > 0) {
      staleSaves--;
      throw StateError('stale');
    }
    if (saveFailure case final f?) {
      saveFailure = null;
      _getFailure = readBackFailure;
      throw f;
    }
    return super.save(document);
  }

  /// While set, gets wait for it.
  Completer<void>? getGate;

  /// The next get throws [failure].
  void failNextGet(FileSystemException failure) => _getFailure = failure;

  @override
  Future<ScanDocument?> get(String id) async {
    await getGate?.future;
    if (_getFailure case final f?) {
      _getFailure = null;
      throw f;
    }
    return super.get(id);
  }

  @override
  String newOriginalPath(String documentId) =>
      '${dir.path}/$documentId-original-${_next++}.jpg';

  @override
  String newFlatPath(String documentId) =>
      '${dir.path}/$documentId-flat-${_next++}.jpg';
}

/// A [PageFlattener] that writes a stand-in file, or throws [failure] once.
class FileFlattener implements PageFlattener {
  Exception? failure;
  final flattened = <({String source, String output})>[];

  /// While set, flattens wait for it.
  Completer<void>? gate;

  /// Also writes the preview the real flattener leaves next to the flat page.
  var previews = false;

  @override
  Future<PixelSize> flatten({
    required String sourcePath,
    required PageOutline outline,
    required PageSizeChoice pageSize,
    required String outputPath,
  }) async {
    await gate?.future;
    if (failure case final f?) {
      failure = null;
      throw f;
    }
    if (!File(sourcePath).existsSync()) {
      throw const FlattenException(FlattenFailure.sourceMissing, 'gone');
    }
    writePng(outputPath);
    if (previews) writePng(ImagePageFlattener.previewPathFor(outputPath));
    flattened.add((source: sourcePath, output: outputPath));
    return const PixelSize(10, 14);
  }

  @override
  Future<void> render({
    required String flatPath,
    required ScanFilter filter,
    required int quarterTurns,
    required String outputPath,
    int? maxDimension,
  }) async => writePng(outputPath);
}

/// Writes a 4 x 6 white PNG to [path] and returns [path].
String writePng(String path) {
  File(path).writeAsBytesSync(img.encodePng(img.Image(width: 4, height: 6)));
  return path;
}

/// A camera that opens at once and hands out the next of [shots].
class FakeCamera implements ScanCamera {
  FakeCamera(this.shots);

  final List<String> Function() shots;
  var closes = 0;

  @override
  Future<void> open() async {}

  @override
  Size get previewSize => const Size(300, 400);

  @override
  Widget buildPreview() => const ColoredBox(color: Colors.grey);

  @override
  Future<void> startFrames(ValueChanged<CameraFrame> onFrame) async {}

  @override
  Future<void> stopFrames() async {}

  @override
  Future<void> setFlash(FlashSetting setting) async {}

  @override
  Future<String> takePicture() async => shots().removeAt(0);

  @override
  Future<void> close() async => closes++;
}

class FakeImporter implements PhotoImporter {
  String? Function() next = () => null;

  /// While set, picks wait for it.
  Completer<void>? gate;
  var calls = 0;

  @override
  Future<String?> pickPhoto() async {
    calls++;
    await gate?.future;
    return next();
  }
}

/// Writes a small photo under [dir].
String photoIn(Directory dir, String name) => writePng('${dir.path}/$name.png');

/// A detector that finds an inset page, or throws [failure]; while [gate] is set it waits for it.
class SwitchDetector implements PageDetector {
  Object? failure;
  Completer<void>? gate;
  var calls = 0;

  /// Finds no page instead.
  var none = false;

  @override
  Future<PageOutline?> detect(String imagePath) async {
    calls++;
    await gate?.future;
    if (failure case final f?) throw f;
    if (none) return null;
    return PageOutline(Corners.inset());
  }

  @override
  Future<PageOutline?> detectFrame(LumaFrame frame) async => null;
}

/// Decodes [path] into the image cache the editor reads from, so it shows at once.
Future<void> precache(String path) async {
  final done = Completer<void>();
  final stream = editorPhoto(path).resolve(ImageConfiguration.empty);
  final listener = ImageStreamListener(
    (info, _) => done.complete(),
    onError: (e, _) => done.completeError(e),
  );
  stream.addListener(listener);
  await done.future;
  stream.removeListener(listener);
}
