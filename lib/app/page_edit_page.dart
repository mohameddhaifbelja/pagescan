import 'dart:io';

import 'package:flutter/material.dart';

import '../core/model/page_outline.dart';
import '../core/model/page_size_choice.dart';
import '../core/page_detector.dart';
import '../detect/opencv_page_detector.dart';
import '../flatten/raster_io.dart';
import '../ui/editor/outline_editor_screen.dart';
import '../ui/theme/tokens.dart';

/// Finds the page on [photoPath] unless [outline] is given, then shows the editor; one flatten runs at a time.
class PageEditPage extends StatefulWidget {
  const PageEditPage({
    super.key,
    required this.photoPath,
    required this.detector,
    required this.outline,
    required this.pageSize,
    required this.pageLabel,
    required this.onConfirm,
    required this.onRetake,
    required this.onBack,
  });

  final String photoPath;
  final PageDetector detector;

  /// The outline to start from; null looks for the page first.
  final PageOutline? outline;
  final PageSizeChoice pageSize;
  final String pageLabel;

  /// Flattens and saves the page; a [FlattenException] or [FileSystemException] keeps the editor open with a message.
  final Future<void> Function(PageOutline outline, PageSizeChoice pageSize)
  onConfirm;
  final VoidCallback onRetake;
  final VoidCallback onBack;

  @override
  State<PageEditPage> createState() => _PageEditPageState();
}

class _PageEditPageState extends State<PageEditPage> {
  late bool _looking = widget.outline == null;
  late PageOutline? _found = widget.outline;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    if (_looking) _lookOnce();
  }

  Future<void> _lookOnce() async {
    final found = await _detect();
    if (mounted) {
      setState(() {
        _found = found;
        _looking = false;
      });
    }
  }

  /// The page on the photo, or null with a message when detection failed.
  Future<PageOutline?> _detect() async {
    try {
      return await widget.detector.detect(widget.photoPath);
    } on UnreadableImageException catch (e) {
      debugPrint('Detection could not read the photo: $e');
      _tell(
        'Could not look for the page in this photo. Drag the corners yourself.',
      );
    } on Exception catch (e) {
      debugPrint('Detection failed: $e');
      _tell('Could not look for the page. Drag the corners yourself.');
    }
    return null;
  }

  /// Detect again: a failure is logged and the editor then says no page was found.
  Future<PageOutline?> _detectAgain() async {
    try {
      return await widget.detector.detect(widget.photoPath);
    } on Exception catch (e) {
      debugPrint('Detect again failed: $e');
      return null;
    }
  }

  Future<void> _confirm(PageOutline outline, PageSizeChoice pageSize) async {
    if (_saving) return;
    setState(() => _saving = true);
    try {
      await widget.onConfirm(outline, pageSize);
    } on FlattenException catch (e) {
      debugPrint('Flatten failed: $e');
      _tell(switch (e.reason) {
        FlattenFailure.sourceMissing => 'The photo is gone. Retake the page.',
        FlattenFailure.sourceUndecodable =>
          'This photo is too large or cannot be read. Retake the page.',
      });
    } on FileSystemException catch (e) {
      debugPrint('Saving the page failed: ${e.message}');
      _tell(
        'Could not save the page. Check there is free space and try again.',
      );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  void _tell(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  /// System back leaves like the editor's own back, never while a page is being saved.
  @override
  Widget build(BuildContext context) => PopScope(
    canPop: false,
    onPopInvokedWithResult: (didPop, _) {
      if (!didPop && !_saving) widget.onBack();
    },
    child: _looking
        ? const Scaffold(
            backgroundColor: AppColors.darkGround,
            body: Center(
              child: CircularProgressIndicator(color: AppColors.outline),
            ),
          )
        : Stack(
            children: [
              OutlineEditorScreen(
                photoPath: widget.photoPath,
                initialOutline: _found,
                initialPageSize: widget.pageSize,
                pageLabel: widget.pageLabel,
                autoDetected: widget.outline == null && _found != null,
                onConfirm: _confirm,
                onRetake: widget.onRetake,
                onBack: widget.onBack,
                onDetectAgain: _detectAgain,
              ),
              if (_saving) ...[
                const ModalBarrier(dismissible: false),
                const Center(
                  child: CircularProgressIndicator(color: AppColors.outline),
                ),
              ],
            ],
          ),
  );
}
