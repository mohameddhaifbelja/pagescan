import 'dart:async';
import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pagescan/core/corner_detector.dart';
import 'package:pagescan/core/model/corners.dart';
import 'package:pagescan/core/model/norm_point.dart';
import 'package:pagescan/core/model/page_size.dart';
import 'package:pagescan/core/model/scan_filter.dart';
import 'package:pagescan/core/model/scan_page.dart';
import 'package:pagescan/core/page_warper.dart';
import 'package:pagescan/imaging/corner_detector_impl.dart';
import 'package:pagescan/imaging/image_page_warper.dart';
import 'package:pagescan/scan_flow.dart';
import 'package:pagescan/session/scan_session.dart';
import 'package:pagescan/ui/capture_camera.dart';

class FakeCamera implements CaptureCamera {
  FakeCamera(this.photoPath);

  final String photoPath;
  bool isOpen = false;

  @override
  Future<void> open() async => isOpen = true;

  @override
  Widget buildPreview() => const SizedBox.expand();

  @override
  Future<String> takePicture() async => photoPath;

  @override
  Future<void> close() async => isOpen = false;
}

class FakeDetector implements CornerDetector {
  Object? error;
  Corners? corners = detected;

  @override
  Future<Corners?> detect(String imagePath) async {
    if (error case final e?) throw e;
    return corners;
  }
}

typedef WarpCall = ({String sourcePath, PixelSize output, String outputPath});

class FakeWarper implements PageWarper {
  final calls = <WarpCall>[];
  Object? error;
  int failOnCall = 1;
  Completer<void>? gate;

  @override
  Future<void> warp({
    required String sourcePath,
    required Corners corners,
    required PixelSize output,
    required ScanFilter filter,
    required String outputPath,
  }) async {
    calls.add((sourcePath: sourcePath, output: output, outputPath: outputPath));
    await gate?.future;
    if (error case final e? when calls.length >= failOnCall) throw e;
    await File(outputPath).writeAsBytes([1, 2, 3]);
  }
}

final detected = Corners(
  topLeft: const NormPoint(0.2, 0.2),
  topRight: const NormPoint(0.8, 0.2),
  bottomRight: const NormPoint(0.8, 0.8),
  bottomLeft: const NormPoint(0.2, 0.8),
);

class Harness {
  Harness(this.root) {
    writeCachePhoto();
  }

  final Directory root;
  final session = ScanSession();
  final detector = FakeDetector();
  final warper = FakeWarper();
  final cameras = <FakeCamera>[];

  String get cachePhoto => '${root.path}/cache.jpg';

  /// Stands in for the camera plugin writing a new shot to its cache.
  void writeCachePhoto() =>
      File(cachePhoto).writeAsBytesSync([0xFF, 0xD8, 0xFF, 0xD9]);

  Future<void> capture() {
    writeCachePhoto();
    return flow.captured(cachePhoto);
  }

  late final flow = ScanFlow(
    session: session,
    detector: detector,
    warper: warper,
    newCamera: () {
      final camera = FakeCamera(cachePhoto);
      cameras.add(camera);
      return camera;
    },
    storageDirectory: () async => Directory('${root.path}/store'),
  );

  /// Scans one page through capture and crop, confirming at [size].
  Future<void> scanPage([PageSize size = const A4()]) async {
    flow.scan();
    await capture();
    await flow.confirm(
      corners: detected,
      pageSize: size,
      filter: ScanFilter.grayscale,
    );
  }
}

void main() {
  late Harness h;

  setUp(() async {
    h = Harness(await Directory.systemTemp.createTemp('scan_flow'));
  });

  tearDown(() => h.root.delete(recursive: true));

  test('scan opens a fresh camera each time', () {
    h.flow.scan();
    final first = (h.flow.stage as CaptureStage).camera;
    h.flow.cancel();
    h.flow.scan();

    expect(h.flow.stage, isA<CaptureStage>());
    expect((h.flow.stage as CaptureStage).camera, isNot(same(first)));
    expect(h.cameras, hasLength(2));
  });

  test('a capture is moved into app storage and detected', () async {
    h.flow.scan();
    await h.flow.captured(h.cachePhoto);

    final stage = h.flow.stage as CropStage;
    expect(stage.corners, detected);
    expect(stage.photoPath, startsWith('${h.root.path}/store/photos/'));
    expect(File(stage.photoPath).readAsBytesSync(), [0xFF, 0xD8, 0xFF, 0xD9]);
    expect(File(h.cachePhoto).existsSync(), isFalse);
    expect(h.flow.progress, isNull);
  });

  test('a photo that cannot be moved into storage is reported', () async {
    await Directory('${h.root.path}/store/photos').create(recursive: true);
    await Process.run('chmod', ['555', h.root.path]);
    addTearDown(() => Process.run('chmod', ['755', h.root.path]));
    h.flow.scan();
    await h.flow.captured(h.cachePhoto);

    expect(h.flow.stage, isA<CaptureStage>());
    expect(h.flow.takeNotice(), startsWith('Could not read the photo'));
    expect(Directory('${h.root.path}/store/photos').listSync(), isEmpty);
  });

  test('a shot that lands after leaving the camera is deleted', () async {
    h.flow.scan();
    await h.flow.cancel();
    await h.flow.captured(h.cachePhoto);

    expect(h.flow.stage, isA<PagesStage>());
    expect(File(h.cachePhoto).existsSync(), isFalse);
    expect(Directory('${h.root.path}/store/photos').existsSync(), isFalse);
  });

  test('no page found starts from the inset quad', () async {
    h.detector.corners = null;
    h.flow.scan();
    await h.flow.captured(h.cachePhoto);

    expect((h.flow.stage as CropStage).corners, Corners.inset());
  });

  test('an unreadable photo starts from the inset quad', () async {
    h.detector.error = const CornerImageException('x', 'undecodable');
    h.flow.scan();
    await h.flow.captured(h.cachePhoto);

    expect((h.flow.stage as CropStage).corners, Corners.inset());
    expect(h.flow.takeNotice(), isNull);
  });

  test('any other detector error is shown and reopens the camera', () async {
    h.detector.error = StateError('boom');
    h.flow.scan();
    await h.flow.captured(h.cachePhoto);

    expect(h.flow.stage, isA<CaptureStage>());
    expect(h.cameras, hasLength(2));
    expect(h.flow.takeNotice(), contains('boom'));
    expect(h.flow.takeNotice(), isNull);
    expect(Directory('${h.root.path}/store/photos').listSync(), isEmpty);
    expect(File(h.cachePhoto).existsSync(), isFalse);
  });

  test('leftovers of an earlier run are deleted', () async {
    await h.scanPage();
    final other = File('${h.root.path}/store/other')..writeAsStringSync('x');
    await h.flow.deleteLeftovers();

    expect(Directory('${h.root.path}/store/photos').existsSync(), isFalse);
    expect(Directory('${h.root.path}/store/pages').existsSync(), isFalse);
    expect(other.existsSync(), isTrue);
    await h.flow.deleteLeftovers();
  });

  test('leftovers that cannot be deleted do not stop the app', () async {
    final flow = ScanFlow(
      session: h.session,
      detector: h.detector,
      warper: h.warper,
      newCamera: () => FakeCamera(h.cachePhoto),
      storageDirectory: () async =>
          throw const FileSystemException('Storage unavailable'),
    );

    await expectLater(flow.deleteLeftovers(), completes);
  });

  test('confirm renders at 200 dpi and adds the page', () async {
    await h.scanPage();

    expect(h.flow.stage, isA<PagesStage>());
    expect(h.warper.calls.single.output, const PixelSize(1654, 2339));
    final page = h.session.pages.single;
    expect(page.filter, ScanFilter.grayscale);
    expect(page.sourcePath, h.warper.calls.single.sourcePath);
    expect(page.renderedPath, startsWith('${h.root.path}/store/pages/'));
    expect(File(page.renderedPath!).readAsBytesSync(), [1, 2, 3]);
  });

  test('the warper writes to a temporary name that is renamed', () async {
    await h.scanPage();

    expect(h.warper.calls.single.outputPath, endsWith('.part'));
    expect(
      Directory('${h.root.path}/store/pages').listSync().map((f) => f.path),
      [h.session.pages.single.renderedPath],
    );
  });

  test('a warp failure is shown, adds no page and keeps the crop', () async {
    h.warper.error = const WarpException(
      WarpFailure.sourceUndecodable,
      'bad photo',
    );
    await h.scanPage();

    expect(h.session.pages, isEmpty);
    expect(h.flow.stage, isA<CropStage>());
    expect(h.flow.progress, isNull);
    expect(h.flow.takeNotice(), contains('bad photo'));
    expect(Directory('${h.root.path}/store/pages').listSync(), isEmpty);
  });

  test('a new page size re-renders earlier pages from their source', () async {
    await h.scanPage();
    final first = h.session.pages.single;
    await h.scanPage(const Letter());

    expect(h.session.pageSize, const Letter());
    final letter = const Letter().toPixels(200);
    expect(h.warper.calls.skip(1).map((c) => c.output), [letter, letter]);
    expect(h.warper.calls[1].sourcePath, first.sourcePath);
    final pages = h.session.pages;
    expect(pages.first.id, first.id);
    expect(pages.first.renderedPath, isNot(first.renderedPath));
    expect(File(first.renderedPath!).existsSync(), isFalse);
    expect(Directory('${h.root.path}/store/pages').listSync(), hasLength(2));
  });

  test('a re-render keeps every page file the session references', () async {
    await h.scanPage();
    final missing = <String>[];
    h.session.addListener(() {
      for (final page in h.session.pages) {
        if (!File(page.renderedPath!).existsSync()) {
          missing.add(page.renderedPath!);
        }
      }
    });
    await h.scanPage(const Letter());

    expect(missing, isEmpty);
  });

  test('a failed re-render leaves the document unchanged', () async {
    await h.scanPage();
    final before = h.session.pages.single;
    h.warper.error = const WarpException(WarpFailure.sourceMissing, 'gone');
    await h.scanPage(const Letter());

    expect(h.session.pageSize, const A4());
    expect(h.session.pages.single.renderedPath, before.renderedPath);
    expect(h.flow.takeNotice(), contains('gone'));
  });

  test('cancel during the commit cannot drop the new page\'s photo', () async {
    await h.scanPage();
    h.flow.scan();
    await h.capture();
    h.session.addListener(h.flow.cancel);
    await h.flow.confirm(
      corners: detected,
      pageSize: const Letter(),
      filter: ScanFilter.grayscale,
    );
    h.session.removeListener(h.flow.cancel);
    await pumpEventQueue();

    expect(h.flow.stage, isA<PagesStage>());
    expect(h.session.pageSize, const Letter());
    expect(h.session.pages, hasLength(2));
    for (final page in h.session.pages) {
      expect(File(page.sourcePath).existsSync(), isTrue);
      expect(File(page.renderedPath!).existsSync(), isTrue);
    }
  });

  test('a re-render failing midway deletes the pages it rendered', () async {
    await h.scanPage();
    final before = h.session.pages.single;
    h.warper
      ..error = const WarpException(WarpFailure.sourceMissing, 'gone')
      ..failOnCall = 3;
    await h.scanPage(const Letter());

    expect(h.warper.calls, hasLength(3));
    expect(h.session.pageSize, const A4());
    expect(h.session.pages, [before]);
    expect(
      Directory('${h.root.path}/store/pages').listSync().map((f) => f.path),
      [before.renderedPath],
    );
  });

  test('discard deletes a removed page\'s photo and rendered page', () async {
    await h.scanPage();
    final page = h.session.pages.single;
    h.session.remove(page.id);
    await h.flow.discard(page);

    expect(File(page.sourcePath).existsSync(), isFalse);
    expect(File(page.renderedPath!).existsSync(), isFalse);
  });

  test('discard keeps files that a page in the session uses', () async {
    await h.scanPage();
    final page = h.session.pages.single;
    h.session
      ..remove(page.id)
      ..add(
        ScanPage(
          id: 'copy',
          sourcePath: page.sourcePath,
          corners: page.corners,
          filter: page.filter,
          renderedPath: page.renderedPath,
        ),
      );
    await h.flow.discard(page);

    expect(File(page.sourcePath).existsSync(), isTrue);
    expect(File(page.renderedPath!).existsSync(), isTrue);
  });

  test('cancel from the crop drops the photo', () async {
    h.flow.scan();
    await h.flow.captured(h.cachePhoto);
    final photo = (h.flow.stage as CropStage).photoPath;
    await h.flow.cancel();

    expect(h.flow.stage, isA<PagesStage>());
    expect(File(photo).existsSync(), isFalse);
  });

  test('cancel and retake do nothing while a page renders', () async {
    h.flow.scan();
    await h.flow.captured(h.cachePhoto);
    final crop = h.flow.stage as CropStage;
    h.warper.gate = Completer();
    final confirming = h.flow.confirm(
      corners: detected,
      pageSize: const A4(),
      filter: ScanFilter.grayscale,
    );
    await pumpEventQueue();
    expect(h.flow.progress, isNotNull);

    await h.flow.cancel();
    await h.flow.retake();

    expect(h.flow.stage, same(crop));
    expect(h.cameras, hasLength(1));
    expect(File(crop.photoPath).existsSync(), isTrue);
    h.warper.gate!.complete();
    await confirming;
    expect(h.session.pages.single.sourcePath, crop.photoPath);
  });

  test('retake drops the photo and opens a new camera', () async {
    h.flow.scan();
    await h.flow.captured(h.cachePhoto);
    final photo = (h.flow.stage as CropStage).photoPath;
    await h.flow.retake();

    expect(h.flow.stage, isA<CaptureStage>());
    expect(h.cameras, hasLength(2));
    expect(File(photo).existsSync(), isFalse);
    expect(File(h.cachePhoto).existsSync(), isFalse);
  });
}
