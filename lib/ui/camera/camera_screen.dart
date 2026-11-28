import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';

import '../../core/model/page_outline.dart';
import '../../core/page_detector.dart';
import '../theme/tokens.dart';
import '../widgets/square_icon_button.dart';
import 'camera_controls.dart';
import 'outline_overlay.dart';
import 'photo_importer.dart';
import 'scan_camera.dart';
import 'steady_outline.dart';

/// The capture screen: live page outline, one or many pages, flash and gallery import; reports events, never navigates.
class CameraScreen extends StatefulWidget {
  const CameraScreen({
    super.key,
    required this.detector,
    required this.camera,
    required this.importer,
    required this.onCaptured,
    required this.onImported,
    required this.onDone,
    required this.onClose,
    this.initialPageCount = 0,
    this.confirmLeave,
    this.onModeChanged,
  });

  final PageDetector detector;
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

  /// Asked before Close or system back leaves with photos taken here; false keeps the camera open.
  final Future<bool> Function(int photos)? confirmLeave;

  /// The user switched between One page and Many pages.
  final ValueChanged<CaptureMode>? onModeChanged;

  @override
  State<CameraScreen> createState() => _CameraScreenState();
}

class _CameraScreenState extends State<CameraScreen>
    with WidgetsBindingObserver {
  static const _holdFor = Duration(milliseconds: 400);

  /// How long the last outline stays through missed detections.
  static const _loseAfter = Duration(milliseconds: 500);

  /// Corner drift, as a share of the frame, that a hand-held phone still counts as steady.
  static const _steadyShift = 0.04;

  bool _ready = false;
  bool _busy = false;
  bool _shooting = false;

  /// Close was tapped or the route popped; results landing later are dropped.
  bool _closed = false;
  CameraFailure? _failure;
  bool _foreground = true;
  bool _closedForPause = false;
  bool _covered = false;

  CaptureMode _mode = CaptureMode.single;
  FlashSetting _flash = FlashSetting.off;
  bool _flashAvailable = true;
  late int _pageCount = widget.initialPageCount;

  bool _streaming = false;
  bool _detecting = false;
  final _live = SteadyOutline();
  PageOutline? _outline;
  int _quarterTurns = 0;
  bool _pageFound = false;
  Timer? _holdTimer;
  Timer? _loseTimer;

  /// Where the page sat when the hold began; drift is measured from here, not frame to frame.
  PageOutline? _anchor;
  bool _detectFailed = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _open();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _covered = ModalRoute.isCurrentOf(context) == false;
    _syncFrames();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _holdTimer?.cancel();
    _loseTimer?.cancel();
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
      _syncFrames();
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
    _syncFrames();
    if (_flash != FlashSetting.off) _setFlash(_flash);
  }

  void _retry() {
    setState(() => _failure = null);
    _open();
  }

  void _syncFrames() {
    final wanted = _ready && !_covered;
    if (wanted == _streaming) return;
    _streaming = wanted;
    if (wanted) {
      _guardFrames(widget.camera.startFrames(_onFrame));
    } else {
      _guardFrames(widget.camera.stopFrames());
      _forgetPage();
    }
  }

  // Frames only draw the outline; capture still works without them.
  static void _guardFrames(Future<void> call) {
    call.onError<CameraError>(
      (e, _) => debugPrint('Camera frames failed: ${e.failure.name}'),
    );
  }

  void _onFrame(CameraFrame frame) {
    if (_detecting || !_streaming) return;
    _detect(frame);
  }

  Future<void> _detect(CameraFrame frame) async {
    _detecting = true;
    try {
      final outline = await widget.detector.detectFrame(frame.luma);
      if (mounted && _streaming) _track(outline, frame.quarterTurns);
    } on Exception catch (e) {
      if (!_detectFailed) debugPrint('Page detection failed: ${e.runtimeType}');
      _detectFailed = true;
      if (mounted && _streaming) _track(null, frame.quarterTurns);
    } finally {
      _detecting = false;
    }
  }

  void _track(PageOutline? detection, int quarterTurns) {
    final tracked = detection == null ? null : _live.track(detection);
    final match = tracked?.match;
    if (tracked == null || match == null) {
      _loseTimer ??= Timer(_loseAfter, () => setState(_forgetPage));
      if (tracked != null) _show(tracked.shown, quarterTurns);
      return;
    }
    _loseTimer?.cancel();
    _loseTimer = null;
    _hold(match);
    _show(tracked.shown, quarterTurns);
  }

  void _show(PageOutline shown, int quarterTurns) => setState(() {
    _outline = shown;
    _quarterTurns = quarterTurns;
  });

  /// Times how long [match] stays near where the hold began; a held-back other region never gets here.
  void _hold(PageOutline match) {
    final anchor = _anchor;
    if (anchor == null || !_steady(anchor, match)) {
      _holdTimer?.cancel();
      _holdTimer = null;
    }
    if (_holdTimer?.isActive == false) _pageFound = true;
    if (!_pageFound && _holdTimer == null) {
      _anchor = match;
      _holdTimer = Timer(_holdFor, () {
        if (_loseTimer == null) setState(() => _pageFound = true);
      });
    }
  }

  void _forgetPage() {
    _holdTimer?.cancel();
    _loseTimer?.cancel();
    _holdTimer = _loseTimer = null;
    _outline = _anchor = null;
    _live.reset();
    _pageFound = false;
  }

  static bool _steady(PageOutline a, PageOutline b) {
    final from = a.corners.asList;
    final to = b.corners.asList;
    for (var i = 0; i < 4; i++) {
      if ((from[i].x - to[i].x).abs() > _steadyShift ||
          (from[i].y - to[i].y).abs() > _steadyShift) {
        return false;
      }
    }
    return true;
  }

  // A still takes seconds on some devices, so the wait is shown and spoken.
  Future<void> _shoot() async {
    if (_busy) return;
    setState(() => _busy = _shooting = true);
    unawaited(
      SemanticsService.sendAnnouncement(
        View.of(context),
        'Taking photo',
        Directionality.of(context),
      ),
    );
    try {
      final path = await widget.camera.takePicture();
      if (_gone) return _discard(path);
      widget.onCaptured(path);
      _added();
    } on CameraError {
      if (!_gone) _tell('Could not take the picture.');
    } finally {
      if (mounted) setState(() => _busy = _shooting = false);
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
      debugPrint('Dropped photo not deleted: ${whyNotDeleted(e)}');
    }
  }

  int get _taken => _pageCount - widget.initialPageCount;

  Future<void> _close() async {
    if (_closed) return;
    final confirm = widget.confirmLeave;
    if (_taken > 0 && confirm != null) {
      if (!await confirm(_taken) || _gone) return;
    }
    _closed = true;
    widget.onClose();
  }

  void _added() {
    setState(() => _pageCount++);
    if (_mode == CaptureMode.single) widget.onDone();
  }

  void _cycleFlash() => _setFlash(
    FlashSetting.values[(_flash.index + 1) % FlashSetting.values.length],
  );

  Future<void> _setFlash(FlashSetting next) async {
    try {
      await widget.camera.setFlash(next);
    } on CameraError {
      if (mounted) setState(() => _flashAvailable = false);
      return;
    }
    if (mounted) setState(() => _flash = next);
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
      canPop: widget.confirmLeave == null || _taken == 0,
      onPopInvokedWithResult: (didPop, _) {
        didPop ? _closed = true : _close();
      },
      child: Scaffold(
        backgroundColor: AppColors.darkGround,
        resizeToAvoidBottomInset: false,
        body: SafeArea(
          maintainBottomViewPadding: true,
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
            onChanged: (mode) {
              setState(() => _mode = mode);
              widget.onModeChanged?.call(mode);
            },
          ),
        ),
        SquareIconButton(
          icon: switch (_flash) {
            _ when !_flashAvailable => Icons.flash_off,
            FlashSetting.off => Icons.flash_off,
            FlashSetting.auto => Icons.flash_auto,
            FlashSetting.on => Icons.flash_on,
          },
          semanticLabel: _flashAvailable
              ? 'Flash ${_flash.name}'
              : 'Flash unavailable',
          onPressed: _ready && _flashAvailable ? _cycleFlash : null,
          tone: AppTone.dark,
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
    final shown = widget.camera.previewSize;
    final outline = _outline;
    return Stack(
      fit: StackFit.expand,
      children: [
        FittedBox(
          fit: BoxFit.cover,
          child: SizedBox.fromSize(
            size: shown,
            child: widget.camera.buildPreview(),
          ),
        ),
        if (outline != null)
          PageOutlineOverlay(
            outline: outline,
            quarterTurns: _quarterTurns,
            shown: shown,
          ),
        Positioned(
          top: AppSpace.s16,
          left: 0,
          right: 0,
          child: Center(child: FinderStatus(pageFound: _pageFound)),
        ),
      ],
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
        ShutterButton(
          onPressed: _ready && !_busy ? _shoot : null,
          busy: _shooting,
        ),
        DoneButton(
          pageCount: _pageCount,
          onPressed: _busy ? null : widget.onDone,
        ),
      ],
    );
  }
}
