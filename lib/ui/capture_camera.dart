import 'package:camera/camera.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

enum CameraFailure { noCamera, permissionDenied, failed }

class CameraError implements Exception {
  const CameraError(this.failure);

  final CameraFailure failure;

  @override
  String toString() => 'CameraError($failure)';
}

/// The camera as the capture screen needs it; every method throws [CameraError].
abstract interface class CaptureCamera {
  /// Opens the back camera; does nothing when already open.
  Future<void> open();

  /// The live preview; only valid while open.
  Widget buildPreview();

  /// Takes a still and returns the path of the JPEG.
  Future<String> takePicture();

  /// Releases the camera; does nothing when already closed.
  Future<void> close();
}

/// [CaptureCamera] backed by the `camera` plugin, at the highest still resolution.
class PluginCaptureCamera implements CaptureCamera {
  CameraController? _controller;

  // The plugin's dispose unbinds app-wide CameraX state, so every open and close
  // of every instance runs in turn, or an old unbind could kill a new preview.
  static Future<void> _turn = Future.value();

  static Future<void> _inTurn(Future<void> Function() body) {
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
    );
    try {
      await controller.initialize();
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
  Widget buildPreview() => CameraPreview(_controller!);

  @override
  Future<String> takePicture() async {
    final controller = _controller;
    if (controller == null) throw const CameraError(CameraFailure.failed);
    try {
      return (await controller.takePicture()).path;
    } on CameraException {
      throw const CameraError(CameraFailure.failed);
    }
  }

  @override
  Future<void> close() => _inTurn(() async {
    final controller = _controller;
    _controller = null;
    if (controller != null) await _dispose(controller);
  });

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
