import 'dart:async';
import 'dart:io';

import 'package:camera_platform_interface/camera_platform_interface.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pagescan/ui/camera/scan_camera.dart';
import 'package:plugin_platform_interface/plugin_platform_interface.dart';

class _FakeCameraPlatform extends CameraPlatform
    with MockPlatformInterfaceMixin {
  bool listThrows = false;
  bool disposeThrows = false;
  bool flashThrows = false;
  bool noCameras = false;
  CameraException? createThrows;
  Completer<void>? pictureGate;
  bool pictureThrows = false;
  String picturePath = '/tmp/still.jpg';
  Completer<void>? disposeGate;
  Completer<void>? initializeGate;
  int created = 0;
  ImageFormatGroup? format;
  final log = <String>[];
  StreamController<CameraImageData>? frames;

  @override
  Future<List<CameraDescription>> availableCameras() async {
    if (listThrows) throw PlatformException(code: 'provider');
    if (noCameras) return const [];
    return const [
      CameraDescription(
        name: 'front',
        lensDirection: CameraLensDirection.front,
        sensorOrientation: 270,
      ),
      CameraDescription(
        name: 'back',
        lensDirection: CameraLensDirection.back,
        sensorOrientation: 90,
      ),
    ];
  }

  @override
  Future<int> createCameraWithSettings(
    CameraDescription description,
    MediaSettings? settings,
  ) async {
    final error = createThrows;
    if (error != null) throw error;
    log.add('init ${++created}');
    return created;
  }

  @override
  Stream<DeviceOrientationChangedEvent> onDeviceOrientationChanged() =>
      const Stream.empty();

  @override
  Stream<CameraErrorEvent> onCameraError(int cameraId) =>
      StreamController<CameraErrorEvent>().stream;

  @override
  Stream<CameraInitializedEvent> onCameraInitialized(int cameraId) =>
      Stream.value(
        CameraInitializedEvent(
          cameraId,
          1600,
          1200,
          ExposureMode.auto,
          false,
          FocusMode.auto,
          false,
        ),
      );

  @override
  Future<void> initializeCamera(
    int cameraId, {
    ImageFormatGroup imageFormatGroup = ImageFormatGroup.unknown,
  }) async {
    format = imageFormatGroup;
    await initializeGate?.future;
  }

  @override
  Future<void> lockCaptureOrientation(
    int cameraId,
    DeviceOrientation orientation,
  ) async => log.add('lock $orientation');

  @override
  bool supportsImageStreaming() => true;

  @override
  Stream<CameraImageData> onStreamedFrameAvailable(
    int cameraId, {
    CameraImageStreamOptions? options,
  }) {
    frames = StreamController<CameraImageData>(
      onCancel: () => log.add('stream stopped'),
    );
    log.add('stream started');
    return frames!.stream;
  }

  @override
  Future<void> setFlashMode(int cameraId, FlashMode mode) async {
    if (flashThrows) throw PlatformException(code: 'flash');
    log.add('flash $mode');
  }

  @override
  Future<XFile> takePicture(int cameraId) async {
    await pictureGate?.future;
    if (pictureThrows) throw CameraException('capture', null);
    log.add('picture');
    return XFile(picturePath);
  }

  @override
  Future<void> dispose(int cameraId) async {
    log.add('dispose $cameraId');
    await disposeGate?.future;
    if (disposeThrows) throw PlatformException(code: 'unbind');
  }
}

Matcher _failure(CameraFailure failure) =>
    throwsA(isA<CameraError>().having((e) => e.failure, 'failure', failure));

void main() {
  late _FakeCameraPlatform platform;

  setUp(() => CameraPlatform.instance = platform = _FakeCameraPlatform());

  test('opens the back camera for YUV frames, locked to portrait', () async {
    final camera = PluginScanCamera();
    await camera.open();

    expect(platform.format, ImageFormatGroup.yuv420);
    expect(platform.log, contains('lock ${DeviceOrientation.portraitUp}'));
    expect(camera.previewSize, const Size(1200, 1600));
  });

  test(
    'frames carry the luminance plane and the sensor quarter turns',
    () async {
      final camera = PluginScanCamera();
      await camera.open();
      final frames = <CameraFrame>[];
      await camera.startFrames(frames.add);

      platform.frames!.add(
        CameraImageData(
          format: const CameraImageFormat(ImageFormatGroup.yuv420, raw: 35),
          width: 4,
          height: 2,
          planes: [
            CameraImagePlane(bytes: Uint8List(12), bytesPerRow: 6),
            CameraImagePlane(bytes: Uint8List(4), bytesPerRow: 4),
          ],
        ),
      );
      await pumpEventQueue();

      final frame = frames.single;
      expect(frame.quarterTurns, 1);
      expect(frame.luma.width, 4);
      expect(frame.luma.height, 2);
      expect(frame.luma.rowStride, 6);
      expect(frame.luma.bytes.length, 12);
    },
  );

  test('close stops the frame stream before releasing the camera', () async {
    final camera = PluginScanCamera();
    await camera.open();
    await camera.startFrames((_) {});

    await camera.close();

    expect(platform.log.skipWhile((e) => e != 'stream started'), [
      'stream started',
      'stream stopped',
      'dispose 1',
    ]);
  });

  test('starting frames twice or stopping when idle does nothing', () async {
    final camera = PluginScanCamera();
    await camera.stopFrames();
    await camera.open();
    await camera.startFrames((_) {});
    await camera.startFrames((_) {});
    await camera.stopFrames();
    await camera.stopFrames();

    expect(platform.log.where((e) => e.startsWith('stream')), [
      'stream started',
      'stream stopped',
    ]);
  });

  test('flash settings map onto the plugin modes', () async {
    final camera = PluginScanCamera();
    await camera.open();

    for (final setting in FlashSetting.values) {
      await camera.setFlash(setting);
    }

    expect(platform.log.where((e) => e.startsWith('flash')), [
      'flash ${FlashMode.off}',
      'flash ${FlashMode.auto}',
      'flash ${FlashMode.always}',
    ]);
  });

  test('a flash the plugin refuses is a CameraError', () async {
    final camera = PluginScanCamera();
    await camera.open();
    platform.flashThrows = true;

    await expectLater(
      camera.setFlash(FlashSetting.on),
      _failure(CameraFailure.failed),
    );
  });

  test('takes a still while frames stream', () async {
    final camera = PluginScanCamera();
    await camera.open();
    await camera.startFrames((_) {});

    expect(await camera.takePicture(), '/tmp/still.jpg');
  });

  test('a failed dispose does not stop the next open', () async {
    final camera = PluginScanCamera();
    await camera.open();
    platform.disposeThrows = true;
    await camera.close();
    platform.disposeThrows = false;

    await camera.open();

    expect(platform.created, 2);
  });

  test(
    'a refused camera permission is permissionDenied, disposed once',
    () async {
      platform.createThrows = CameraException('CameraAccessDenied', '');

      await expectLater(
        PluginScanCamera().open(),
        _failure(CameraFailure.permissionDenied),
      );
      expect(platform.log.where((e) => e.startsWith('dispose')), hasLength(1));
    },
  );

  test('a device without cameras is noCamera', () async {
    platform.noCameras = true;

    await expectLater(
      PluginScanCamera().open(),
      _failure(CameraFailure.noCamera),
    );
  });

  test('close waits for a still in flight and the photo survives', () async {
    final camera = PluginScanCamera();
    await camera.open();
    platform.pictureGate = Completer();
    final shot = camera.takePicture();
    await pumpEventQueue();
    final closing = camera.close();
    await pumpEventQueue();

    expect(platform.log, isNot(contains('dispose 1')));

    platform.pictureGate!.complete();
    expect(await shot, '/tmp/still.jpg');
    await closing;
    expect(platform.log.skipWhile((e) => e != 'picture'), [
      'picture',
      'dispose 1',
    ]);
  });

  test('a capture that never returns gives up and frees the camera', () async {
    final camera = PluginScanCamera(
      captureLimit: const Duration(milliseconds: 50),
    );
    await camera.open();
    platform.pictureGate = Completer();

    await expectLater(camera.takePicture(), _failure(CameraFailure.failed));
    await camera.close();
    await PluginScanCamera().open();

    expect(platform.created, 2);
  });

  test('a capture that lands after giving up has its file deleted', () async {
    final dir = await Directory.systemTemp.createTemp('late-shot');
    addTearDown(() => dir.delete(recursive: true));
    final late = File('${dir.path}/late.jpg')..writeAsBytesSync([1]);
    final camera = PluginScanCamera(
      captureLimit: const Duration(milliseconds: 50),
    );
    await camera.open();
    platform
      ..pictureGate = Completer()
      ..picturePath = late.path;

    await expectLater(camera.takePicture(), _failure(CameraFailure.failed));
    platform.pictureGate!.complete();
    for (var i = 0; i < 100 && late.existsSync(); i++) {
      await Future<void>.delayed(const Duration(milliseconds: 10));
    }

    expect(late.existsSync(), isFalse);
    await camera.close();
  });

  test(
    'a late photo that cannot be deleted is logged without its path',
    () async {
      final logged = <String?>[];
      final print = debugPrint;
      debugPrint = (message, {wrapWidth}) => logged.add(message);
      addTearDown(() => debugPrint = print);
      final camera = PluginScanCamera(
        captureLimit: const Duration(milliseconds: 50),
      );
      await camera.open();
      platform
        ..pictureGate = Completer()
        ..picturePath = '/secret/scans/missing.jpg';

      await expectLater(camera.takePicture(), _failure(CameraFailure.failed));
      platform.pictureGate!.complete();
      for (var i = 0; i < 100 && logged.isEmpty; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 10));
      }

      expect(logged, [
        'Late photo not deleted: PathNotFoundException (errno 2)',
      ]);
      await camera.close();
    },
  );

  test('a capture that times out and then fails raises nothing late', () async {
    final logged = <String?>[];
    final print = debugPrint;
    debugPrint = (message, {wrapWidth}) => logged.add(message);
    addTearDown(() => debugPrint = print);
    final camera = PluginScanCamera(
      captureLimit: const Duration(milliseconds: 50),
    );
    await camera.open();
    platform
      ..pictureGate = Completer()
      ..pictureThrows = true;

    await expectLater(camera.takePicture(), _failure(CameraFailure.failed));
    platform.pictureGate!.complete();
    await pumpEventQueue();

    expect(logged, isEmpty);
    await camera.close();
  });

  test('a failed delete is told by error type and errno only', () {
    const e = FileSystemException(
      'Cannot delete file',
      '/secret/scans/a.jpg',
      OSError('Permission denied', 13),
    );

    expect(whyNotDeleted(e), 'FileSystemException (errno 13)');
    expect(
      whyNotDeleted(const FileSystemException('Cannot delete file')),
      'FileSystemException (no errno)',
    );
  });

  test('a platform error listing cameras is a CameraError', () async {
    platform.listThrows = true;

    await expectLater(
      PluginScanCamera().open(),
      _failure(CameraFailure.failed),
    );
  });

  test('a new camera waits for another camera\'s dispose to finish', () async {
    final first = PluginScanCamera();
    await first.open();
    platform.disposeGate = Completer();
    final closing = first.close();
    final opening = PluginScanCamera().open();
    await pumpEventQueue();

    expect(platform.created, 1);

    platform.disposeGate!.complete();
    await closing;
    await opening;
    expect(platform.created, 2);
  });

  test(
    'a camera closed while opening is disposed before the next opens',
    () async {
      platform.initializeGate = Completer();
      final first = PluginScanCamera();
      final firstOpening = first.open();
      await pumpEventQueue();
      final closing = first.close();
      final opening = PluginScanCamera().open();
      await pumpEventQueue();

      expect(platform.log.where((e) => !e.startsWith('lock')), ['init 1']);

      platform.initializeGate!.complete();
      await firstOpening;
      await closing;
      await opening;
      expect(platform.log.where((e) => !e.startsWith('lock')), [
        'init 1',
        'dispose 1',
        'init 2',
      ]);
    },
  );

  test('using a closed camera is a CameraError', () async {
    final camera = PluginScanCamera();

    await expectLater(camera.takePicture(), _failure(CameraFailure.failed));
    await expectLater(
      camera.startFrames((_) {}),
      _failure(CameraFailure.failed),
    );
  });
}
