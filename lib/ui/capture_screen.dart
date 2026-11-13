import 'package:flutter/material.dart';

import 'capture_camera.dart';

/// Full-screen camera preview with a shutter; reports each photo's path.
class CaptureScreen extends StatefulWidget {
  const CaptureScreen({
    super.key,
    required this.camera,
    required this.onCaptured,
    required this.onClose,
  });

  final CaptureCamera camera;
  final ValueChanged<String> onCaptured;

  /// Leaves the camera, as the back button does.
  final VoidCallback onClose;

  @override
  State<CaptureScreen> createState() => _CaptureScreenState();
}

class _CaptureScreenState extends State<CaptureScreen>
    with WidgetsBindingObserver {
  bool _ready = false;
  bool _busy = false;
  CameraFailure? _failure;
  bool _foreground = true;
  bool _closedForPause = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _open();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    widget.camera.close();
    super.dispose();
  }

  // The permission dialog itself pauses the app, so resume only reopens a
  // camera that a pause closed; anything else would re-prompt in a loop.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.inactive) {
      _foreground = false;
      if (!_ready) return;
      setState(() => _ready = false);
      _closedForPause = true;
      widget.camera.close();
    } else if (state == AppLifecycleState.resumed) {
      _foreground = true;
      if (!_closedForPause) return;
      _closedForPause = false;
      _open();
    }
  }

  Future<void> _open() async {
    final camera = widget.camera;
    try {
      await camera.open();
    } on CameraError catch (e) {
      if (mounted) setState(() => _failure = e.failure);
      return;
    }
    if (!mounted) {
      await camera.close();
      return;
    }
    if (!_foreground) {
      _closedForPause = true;
      await camera.close();
      return;
    }
    setState(() => _ready = true);
  }

  void _retry() {
    setState(() => _failure = null);
    _open();
  }

  Future<void> _shoot() async {
    setState(() => _busy = true);
    try {
      widget.onCaptured(await widget.camera.takePicture());
    } on CameraError {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not take the picture.')),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final failure = _failure;
    return Scaffold(
      backgroundColor: Colors.black,
      body: Stack(
        children: [
          if (failure != null)
            _FailureView(failure: failure, onRetry: _retry)
          else if (!_ready)
            const Center(child: CircularProgressIndicator())
          else ...[
            Center(child: widget.camera.buildPreview()),
            Align(
              alignment: Alignment.bottomCenter,
              child: SafeArea(
                minimum: const EdgeInsets.only(bottom: 24),
                child: IconButton.filled(
                  tooltip: 'Take picture',
                  iconSize: 48,
                  onPressed: _busy ? null : _shoot,
                  icon: const Icon(Icons.camera_alt),
                ),
              ),
            ),
          ],
          SafeArea(
            child: IconButton(
              tooltip: 'Close camera',
              color: Colors.white,
              onPressed: widget.onClose,
              icon: const Icon(Icons.close),
            ),
          ),
        ],
      ),
    );
  }
}

class _FailureView extends StatelessWidget {
  const _FailureView({required this.failure, required this.onRetry});

  final CameraFailure failure;
  final VoidCallback onRetry;

  String get _message => switch (failure) {
    CameraFailure.noCamera => 'No camera found on this device.',
    CameraFailure.permissionDenied =>
      'Camera access is off. Allow it when asked, or in Settings > Apps > '
          'pagescan > Permissions.',
    CameraFailure.failed => 'Could not start the camera.',
  };

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              _message,
              textAlign: TextAlign.center,
              style: const TextStyle(color: Colors.white),
            ),
            const SizedBox(height: 16),
            FilledButton(onPressed: onRetry, child: const Text('Retry')),
          ],
        ),
      ),
    );
  }
}
