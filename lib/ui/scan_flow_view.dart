import 'package:flutter/material.dart';

import '../core/model/scan_filter.dart';
import '../export/pdf_export_service.dart';
import '../scan_flow.dart';
import 'capture_screen.dart';
import 'crop_screen.dart';
import 'pages_screen.dart';

/// Shows the screen for the flow's stage, its progress and its messages.
class ScanFlowView extends StatefulWidget {
  const ScanFlowView({
    super.key,
    required this.flow,
    required this.exportService,
  });

  final ScanFlow flow;
  final PdfExportService exportService;

  @override
  State<ScanFlowView> createState() => _ScanFlowViewState();
}

class _ScanFlowViewState extends State<ScanFlowView> {
  ScanFlow get _flow => widget.flow;

  @override
  void initState() {
    super.initState();
    _flow.addListener(_showNotice);
  }

  @override
  void dispose() {
    _flow.removeListener(_showNotice);
    super.dispose();
  }

  void _showNotice() {
    final notice = _flow.takeNotice();
    if (notice == null) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(notice)));
  }

  // A pending undo would bring back a page rendered at the old size.
  void _scan() {
    ScaffoldMessenger.of(context).removeCurrentSnackBar();
    _flow.scan();
  }

  Widget _screen(ScanStage stage) => switch (stage) {
    PagesStage() => PagesScreen(
      session: _flow.session,
      onScan: _scan,
      onExport: ({required jpegQuality, required fileName}) =>
          widget.exportService.exportAndShare(
            _flow.session,
            jpegQuality: jpegQuality,
            fileName: fileName,
          ),
      onDiscard: _flow.discard,
    ),
    CaptureStage(:final camera) => CaptureScreen(
      key: ObjectKey(camera),
      camera: camera,
      onCaptured: _flow.captured,
    ),
    DetectingStage() => const Scaffold(backgroundColor: Colors.black),
    CropStage(:final photoPath, :final corners) => CropScreen(
      key: ValueKey(photoPath),
      imagePath: photoPath,
      initialCorners: corners,
      initialPageSize: _flow.session.pageSize,
      initialFilter: ScanFilter.color,
      onConfirm: _flow.confirm,
      onRetake: _flow.retake,
    ),
  };

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: _flow,
      builder: (context, _) {
        final progress = _flow.progress;
        return PopScope(
          canPop: _flow.stage is PagesStage,
          onPopInvokedWithResult: (didPop, _) {
            if (!didPop) _flow.cancel();
          },
          child: Stack(
            children: [
              _screen(_flow.stage),
              if (progress != null) _ProgressOverlay(message: progress),
            ],
          ),
        );
      },
    );
  }
}

class _ProgressOverlay extends StatelessWidget {
  const _ProgressOverlay({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        const ModalBarrier(dismissible: false, color: Colors.black54),
        Center(
          child: Card(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const CircularProgressIndicator(),
                  const SizedBox(height: 16),
                  Text(message),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}
