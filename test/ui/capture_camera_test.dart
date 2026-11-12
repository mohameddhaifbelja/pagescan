import 'dart:async';

import 'package:camera_platform_interface/camera_platform_interface.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pagescan/ui/capture_camera.dart';
import 'package:plugin_platform_interface/plugin_platform_interface.dart';

class _FakeCameraPlatform extends CameraPlatform
    with MockPlatformInterfaceMixin {
  bool listThrows = false;
  bool disposeThrows = false;
  Completer<void>? disposeGate;
  Completer<void>? initializeGate;
  int created = 0;
  final log = <String>[];

  @override
  Future<List<CameraDescription>> availableCameras() async {
    if (listThrows) throw PlatformException(code: 'provider');
    return const [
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
          10,
          10,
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
  }) async => initializeGate?.future;

  @override
  Future<void> dispose(int cameraId) async {
    log.add('dispose $cameraId');
    await disposeGate?.future;
    if (disposeThrows) throw PlatformException(code: 'unbind');
  }
}

void main() {
  late _FakeCameraPlatform platform;

  setUp(() => CameraPlatform.instance = platform = _FakeCameraPlatform());

  test('a failed dispose does not stop the next open', () async {
    final camera = PluginCaptureCamera();
    await camera.open();
    platform.disposeThrows = true;
    await camera.close();
    platform.disposeThrows = false;

    await camera.open();

    expect(platform.created, 2);
  });

  test('a platform error listing cameras is a CameraError', () async {
    platform.listThrows = true;

    await expectLater(
      PluginCaptureCamera().open(),
      throwsA(
        isA<CameraError>().having(
          (e) => e.failure,
          'failure',
          CameraFailure.failed,
        ),
      ),
    );
  });

  test('open waits for the previous dispose to finish', () async {
    final camera = PluginCaptureCamera();
    await camera.open();
    platform.disposeGate = Completer();
    final closing = camera.close();
    final opening = camera.open();
    await pumpEventQueue();

    expect(platform.created, 1);

    platform.disposeGate!.complete();
    await closing;
    await opening;
    expect(platform.created, 2);
  });

  test('a new camera waits for another camera\'s dispose to finish', () async {
    final first = PluginCaptureCamera();
    await first.open();
    platform.disposeGate = Completer();
    final closing = first.close();
    final opening = PluginCaptureCamera().open();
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
      final first = PluginCaptureCamera();
      final firstOpening = first.open();
      await pumpEventQueue();
      final closing = first.close();
      final opening = PluginCaptureCamera().open();
      await pumpEventQueue();

      expect(platform.log, ['init 1']);

      platform.initializeGate!.complete();
      await firstOpening;
      await closing;
      await opening;
      expect(platform.log, ['init 1', 'dispose 1', 'init 2']);
    },
  );

  test('taking a picture with a closed camera is a CameraError', () async {
    await expectLater(
      PluginCaptureCamera().takePicture(),
      throwsA(
        isA<CameraError>().having(
          (e) => e.failure,
          'failure',
          CameraFailure.failed,
        ),
      ),
    );
  });
}
