import 'dart:io';

import 'package:flutter/material.dart';

import '../core/model/page_outline.dart';
import '../core/model/page_size_choice.dart';
import '../core/page_detector.dart';
import '../flatten/raster_io.dart';
import '../ui/editor/outline_canvas.dart';
import '../ui/editor/outline_editor_screen.dart';
import '../ui/theme/tokens.dart';
import '../ui/widgets/square_icon_button.dart';
import 'error_text.dart';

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

  /// Flattens and saves the page; on any failure the editor stays open with a message.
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
  String? _message;
  double? _messageTop;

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
    } on UnreadableImageException {
      debugPrint('Detection could not read the photo.');
      _tell(
        'Could not look for the page in this photo. Drag the corners yourself.',
      );
    } catch (e, stack) {
      _report(e, stack, 'while looking for the page');
      _tell('Could not look for the page. Drag the corners yourself.');
    }
    return null;
  }

  /// Detect again: a found page clears an old message; a failure is logged and the editor then says no page was found.
  Future<PageOutline?> _detectAgain() async {
    try {
      final found = await widget.detector.detect(widget.photoPath);
      if (mounted) setState(() => _message = null);
      return found;
    } on UnreadableImageException {
      debugPrint('Detection could not read the photo.');
      return null;
    } catch (e, stack) {
      _report(e, stack, 'while looking for the page again');
      return null;
    }
  }

  Future<void> _confirm(PageOutline outline, PageSizeChoice pageSize) async {
    if (_saving) return;
    setState(() {
      _saving = true;
      _message = null;
    });
    try {
      await widget.onConfirm(outline, pageSize);
    } on FlattenException catch (e) {
      debugPrint('Flatten failed: ${e.reason.name}');
      _tell(switch (e.reason) {
        FlattenFailure.sourceMissing => 'The photo is gone. Retake the page.',
        FlattenFailure.sourceUndecodable =>
          'This photo cannot be read. Retake the page.',
        FlattenFailure.sourceTooLarge =>
          'This photo is too large to flatten. Retake the page.',
      });
    } on FileSystemException catch (e) {
      debugPrint('Saving the page failed: ${describeError(e)}');
      _tell(
        'Could not save the page. Check there is free space and try again.',
      );
    } catch (e, stack) {
      _report(e, stack, 'while saving the page');
      _tell('Could not save the page. Try again.');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  void _report(Object error, StackTrace stack, String doing) =>
      FlutterError.reportError(
        FlutterErrorDetails(
          exception: error,
          stack: stack,
          library: 'pagescan',
          context: ErrorDescription(doing),
        ),
      );

  void _tell(String message) {
    if (!mounted) return;
    setState(() => _message = message);
    WidgetsBinding.instance.addPostFrameCallback((_) => _placeMessage());
  }

  /// Puts the message at the top of the photo, below the editor's header.
  void _placeMessage() {
    if (!mounted) return;
    final page = context.findRenderObject();
    RenderBox? canvas;
    void visit(Element e) {
      if (canvas != null) return;
      if (e.widget is OutlineCanvas) {
        canvas = e.renderObject as RenderBox?;
        return;
      }
      e.visitChildren(visit);
    }

    context.visitChildElements(visit);
    if (canvas == null) {
      // The photo is still decoding: look again after the next frame.
      WidgetsBinding.instance.addPostFrameCallback((_) => _placeMessage());
      return;
    }
    final top = canvas?.localToGlobal(Offset.zero, ancestor: page).dy;
    if (top != null && top != _messageTop) setState(() => _messageTop = top);
  }

  /// System back leaves like the editor's own back, never while a page is being saved.
  @override
  Widget build(BuildContext context) => PopScope(
    canPop: false,
    onPopInvokedWithResult: (didPop, _) {
      if (!didPop && !_saving) widget.onBack();
    },
    child: _looking
        ? Scaffold(
            backgroundColor: AppColors.darkGround,
            body: SafeArea(
              child: Stack(
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(
                      AppSpace.s16,
                      AppSpace.s8,
                      AppSpace.s16,
                      0,
                    ),
                    child: SquareIconButton(
                      icon: Icons.chevron_left,
                      semanticLabel: 'Back',
                      tone: AppTone.dark,
                      onPressed: widget.onBack,
                    ),
                  ),
                  const Center(
                    child: CircularProgressIndicator(color: AppColors.outline),
                  ),
                ],
              ),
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
              if (_message case final message?)
                Positioned(
                  // Until the photo is laid out: below the status bar and header.
                  top:
                      _messageTop ??
                      MediaQuery.paddingOf(context).top + 3 * AppSpace.s24,
                  left: AppSpace.s24,
                  right: AppSpace.s24,
                  child: _MessageStrip(
                    message: message,
                    onClose: () => setState(() => _message = null),
                  ),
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

/// A message over the top of the photo, read out when it appears.
class _MessageStrip extends StatelessWidget {
  const _MessageStrip({required this.message, required this.onClose});

  final String message;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) => Stack(
    children: [
      // Only the close button takes touches; drags elsewhere reach the corner handles underneath.
      const Positioned.fill(
        child: IgnorePointer(
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: AppColors.darkGround,
              borderRadius: AppRadius.r12,
            ),
          ),
        ),
      ),
      Material(
        type: MaterialType.transparency,
        child: Padding(
          padding: const EdgeInsets.only(left: AppSpace.s16),
          child: Row(
            children: [
              Expanded(
                child: IgnorePointer(
                  child: Semantics(
                    liveRegion: true,
                    child: Text(
                      message,
                      style: AppType.bodySmall.copyWith(
                        color: AppColors.onDark,
                      ),
                    ),
                  ),
                ),
              ),
              IconButton(
                icon: const Icon(
                  Icons.close,
                  color: AppColors.onDark,
                  semanticLabel: 'Close message',
                ),
                constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
                onPressed: onClose,
              ),
            ],
          ),
        ),
      ),
    ],
  );
}
