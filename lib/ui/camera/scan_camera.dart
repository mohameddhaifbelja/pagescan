import 'dart:async';
import 'dart:io';

import 'package:camera/camera.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../core/page_detector.dart';

enum CameraFailure { noCamera, permissionDenied, failed }

class CameraError implements Exception {
  const CameraError(this.failure);

  final CameraFailure failure;

  @override
  String toString() => 'CameraError($failure)';
}

enum FlashSetting { off, auto, on }

/// Why a photo could not be deleted: error type and errno, no message or path.
String whyNotDeleted(FileSystemException e) {
  final errno = e.osError?.errorCode;
  return '${e.runtimeType} (${errno == null ? 'no errno' : 'errno $errno'})';
}

/// A preview frame's luminance as the sensor delivered it, and the clockwise quarter turns that stand it upright.
class CameraFrame {
  const CameraFrame(this.luma, this.quarterTurns);

  final LumaFrame luma;
  final int quarterTurns;
}

/// The camera as the scan screen needs it; every method throws [CameraError].
abstract interface class ScanCamera {
  /// Opens the back camera; does nothing when already open.
  Future<void> open();

  /// The preview as shown upright in portrait; only valid while open.
  Size get previewSize;

  /// The live preview, laid out at [previewSize]; only valid while open.
  Widget buildPreview();

  /// Streams preview frames to [onFrame]; does nothing when already streaming.
  Future<void> startFrames(ValueChanged<CameraFrame> onFrame);

  /// Stops the frame stream; does nothing when not streaming.
  Future<void> stopFrames();

  Future<void> setFlash(FlashSetting setting);

  /// Takes a full-resolution still and returns the path of the JPEG.
  Future<String> takePicture();

  /// Stops frames and releases the camera; does nothing when already closed.
  Future<void> close();
}

/// [ScanCamera] backed by the `camera` plugin, at the highest still resolution.
class PluginScanCamera implements ScanCamera {
  PluginScanCamera({this.captureLimit = const Duration(seconds: 10)});

  /// A capture that hangs gives up after this, so it cannot hold the shared queue forever.
  final Duration captureLimit;

  CameraController? _controller;

  // The plugin's dispose unbinds app-wide CameraX state, so every open and close
  // of every instance runs in turn, or an old unbind could kill a new preview.
  static Future<void> _turn = Future.value();

  static Future<T> _inTurn<T>(Future<T> Function() body) {
    final result = _turn.then((_) => body());
    _turn = result.then((_) {}, onError: (_) {});
    return result;
  }

  @override
  Future<void> open() => _inTurn(_open);

  Future<void> _open() async {
    if (_controller != null) return;
    final controller = CameraController(
      await _backCamera(),
      ResolutionPreset.max,
      enableAudio: false,
      imageFormatGroup: ImageFormatGroup.yuv420,
    );
    try {
      await controller.initialize();
      await controller.lockCaptureOrientation(DeviceOrientation.portraitUp);
    } on CameraException catch (e) {
      await _dispose(controller);
      throw CameraError(
        e.code == 'CameraAccessDenied'
            ? CameraFailure.permissionDenied
            : CameraFailure.failed,
      );
    }
    _controller = controller;
  }

  @override
  Size get previewSize {
    final sensor = _require().value.previewSize!;
    return Size(sensor.height, sensor.width);
  }

  @override
  Widget buildPreview() => CameraPreview(_require());

  @override
  Future<void> startFrames(ValueChanged<CameraFrame> onFrame) async {
    final controller = _require();
    if (controller.value.isStreamingImages) return;
    final turns = controller.description.sensorOrientation ~/ 90;
    await _guard(
      () => controller.startImageStream(
        (image) => onFrame(CameraFrame(_luma(image), turns)),
      ),
    );
  }

  @override
  Future<void> stopFrames() async {
    final controller = _controller;
    if (controller == null || !controller.value.isStreamingImages) return;
    await _guard(controller.stopImageStream);
  }

  @override
  Future<void> setFlash(FlashSetting setting) => _guard(
    () => _require().setFlashMode(switch (setting) {
      FlashSetting.off => FlashMode.off,
      FlashSetting.auto => FlashMode.auto,
      FlashSetting.on => FlashMode.always,
    }),
  );

  @override
  Future<String> takePicture() => _inTurn(() async {
    final capture = _guard(_require().takePicture);
    try {
      return (await capture.timeout(captureLimit)).path;
    } on TimeoutException {
      unawaited(_deleteWhenLanded(capture));
      throw const CameraError(CameraFailure.failed);
    }
  });

  /// Nobody will own a photo that lands after its capture gave up, so remove it.
  static Future<void> _deleteWhenLanded(Future<XFile> capture) async {
    try {
      await File((await capture).path).delete();
    } on CameraError {
      return;
    } on FileSystemException catch (e) {
      debugPrint('Late photo not deleted: ${whyNotDeleted(e)}');
    }
  }

  @override
  Future<void> close() => _inTurn(() async {
    final controller = _controller;
    if (controller == null) return;
    try {
      await stopFrames();
    } on CameraError {
      debugPrint('Camera frame stream did not stop before close');
    }
    _controller = null;
    await _dispose(controller);
  });

  CameraController _require() =>
      _controller ?? (throw const CameraError(CameraFailure.failed));

  // YUV_420_888 puts luminance first, one byte per pixel, rows padded to bytesPerRow.
  static LumaFrame _luma(CameraImage image) {
    final plane = image.planes.first;
    return LumaFrame(
      bytes: plane.bytes,
      width: image.width,
      height: image.height,
      rowStride: plane.bytesPerRow,
    );
  }

  static Future<T> _guard<T>(Future<T> Function() call) async {
    try {
      return await call();
    } on CameraException {
      throw const CameraError(CameraFailure.failed);
    }
  }

  // A failed dispose is only logged: the camera is gone either way.
  static Future<void> _dispose(CameraController controller) async {
    try {
      await controller.dispose();
    } on PlatformException catch (e) {
      debugPrint('Camera dispose failed: ${e.code}');
    }
  }

  static Future<CameraDescription> _backCamera() async {
    final List<CameraDescription> cameras;
    try {
      cameras = await availableCameras();
    } on CameraException {
      throw const CameraError(CameraFailure.failed);
    } on PlatformException {
      throw const CameraError(CameraFailure.failed);
    }
    if (cameras.isEmpty) throw const CameraError(CameraFailure.noCamera);
    return cameras.firstWhere(
      (c) => c.lensDirection == CameraLensDirection.back,
      orElse: () => cameras.first,
    );
  }
}
