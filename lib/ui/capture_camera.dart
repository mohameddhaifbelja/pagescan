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

  // The plugin's dispose unbinds app-wide CameraX state, so any instance's open
  // waits for the last close to finish or the old unbind could kill the new preview.
  static Future<void>? _closing;

  @override
  Future<void> open() async {
    await _closing;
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
  Future<void> close() async {
    final controller = _controller;
    _controller = null;
    if (controller != null) _closing = _dispose(controller);
    await _closing;
  }

  // A failed dispose is only logged: the stored future must not fail every
  // later open.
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
