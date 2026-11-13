import 'dart:io';

import 'package:flutter/material.dart';

import '../theme/tokens.dart';
import '../widgets/square_icon_button.dart';
import 'camera_controls.dart';
import 'photo_importer.dart';
import 'scan_camera.dart';

/// The capture screen: one or many pages and gallery import; reports events, never navigates.
class CameraScreen extends StatefulWidget {
  const CameraScreen({
    super.key,
    required this.camera,
    required this.importer,
    required this.onCaptured,
    required this.onImported,
    required this.onDone,
    required this.onClose,
    this.initialPageCount = 0,
  });

  final ScanCamera camera;
  final PhotoImporter importer;

  /// Pages already in this session when the screen opens; the badge counts on from here.
  final int initialPageCount;

  /// A new photo: a temp file in the app cache that the receiver owns and deletes; navigate only in [onDone].
  final ValueChanged<String> onCaptured;

  /// A picked photo: a temp file in the app cache that the receiver owns and deletes; navigate only in [onDone].
  final ValueChanged<String> onImported;

  /// The session ends: Done was tapped, or, in one-page mode, synchronously after [onCaptured] or [onImported].
  final VoidCallback onDone;

  /// Close was tapped; fires at most once, and a shot or pick still in flight is then dropped and deleted.
  final VoidCallback onClose;

  @override
  State<CameraScreen> createState() => _CameraScreenState();
}

class _CameraScreenState extends State<CameraScreen>
    with WidgetsBindingObserver {
  bool _ready = false;
  bool _busy = false;

  /// Close was tapped or the route popped; results landing later are dropped.
  bool _closed = false;
  CameraFailure? _failure;
  bool _foreground = true;
  bool _closedForPause = false;

  CaptureMode _mode = CaptureMode.single;
  late int _pageCount = widget.initialPageCount;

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
      final path = await widget.camera.takePicture();
      if (_gone) return _discard(path);
      widget.onCaptured(path);
      _added();
    } on CameraError {
      if (!_gone) _tell('Could not take the picture.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _import() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final path = await widget.importer.pickPhoto();
      if (path == null) return;
      if (_gone) return _discard(path);
      widget.onImported(path);
      _added();
    } on PhotoImportError {
      if (!_gone) _tell('Could not import the photo.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  bool get _gone => !mounted || _closed;

  // Nobody will receive this photo, so its temp file is removed here.
  static void _discard(String path) {
    try {
      File(path).deleteSync();
    } on FileSystemException catch (e) {
      debugPrint('Dropped photo not deleted: ${e.message}');
    }
  }

  void _close() {
    if (_closed) return;
    _closed = true;
    widget.onClose();
  }

  void _added() {
    setState(() => _pageCount++);
    if (_mode == CaptureMode.single) widget.onDone();
  }

  void _tell(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) _closed = true;
      },
      child: Scaffold(
        backgroundColor: AppColors.darkGround,
        body: SafeArea(
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.all(AppSpace.s16),
                child: _topBar(),
              ),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: AppSpace.s16),
                  child: ClipRRect(
                    borderRadius: AppRadius.r24,
                    child: ColoredBox(
                      color: AppColors.onDarkSurface,
                      child: _finder(),
                    ),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  AppSpace.s32,
                  AppSpace.s24,
                  AppSpace.s32,
                  AppSpace.s32,
                ),
                child: _bottomBar(),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _topBar() {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        SquareIconButton(
          icon: Icons.close,
          semanticLabel: 'Close camera',
          onPressed: _close,
          tone: AppTone.dark,
        ),
        Flexible(
          child: CaptureModeSwitch(
            mode: _mode,
            onChanged: (mode) => setState(() => _mode = mode),
          ),
        ),
      ],
    );
  }

  Widget _finder() {
    final failure = _failure;
    if (failure != null) {
      return CameraFailureView(
        failure: failure,
        onRetry: _retry,
        onImport: _busy ? null : _import,
      );
    }
    if (!_ready) {
      return const Center(
        child: CircularProgressIndicator(color: AppColors.outline),
      );
    }
    return FittedBox(
      fit: BoxFit.cover,
      child: SizedBox.fromSize(
        size: widget.camera.previewSize,
        child: widget.camera.buildPreview(),
      ),
    );
  }

  Widget _bottomBar() {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        SquareIconButton(
          icon: Icons.photo_outlined,
          semanticLabel: 'Import from gallery',
          onPressed: _busy ? null : _import,
          tone: AppTone.dark,
          dimension: 56,
        ),
        ShutterButton(onPressed: _ready && !_busy ? _shoot : null),
        DoneButton(
          pageCount: _pageCount,
          onPressed: _busy ? null : widget.onDone,
        ),
      ],
    );
  }
}
