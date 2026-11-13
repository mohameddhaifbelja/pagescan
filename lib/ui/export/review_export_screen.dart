import 'dart:io';

import 'package:flutter/material.dart';

import '../../core/document_store.dart';
import '../../core/model/page_size.dart';
import '../../core/model/page_size_choice.dart';
import '../../core/model/scan_document.dart';
import '../../core/page_flattener.dart';
import '../../export/document_exporter.dart';
import '../../export/export_destinations.dart';
import '../theme/tokens.dart';
import '../widgets/buttons.dart';
import '../widgets/square_icon_button.dart';
import 'export_done_screen.dart';
import 'export_flow.dart';
import 'page_preview_pager.dart';
import 'page_size_field.dart';
import 'segmented_track.dart';

/// Bar width, in unscaled text pixels, below which Save stacks over Share; with the app font 180 breaks "Share PDF" mid-word.
const _barOneRowWidth = 186;

/// "Looks good?": swipe the pages, name the file, pick PDF or images and the page size, then save or share.
class ReviewExportScreen extends StatefulWidget {
  const ReviewExportScreen({
    super.key,
    required this.document,
    required this.store,
    required this.flattener,
    required this.export,
    required this.sharer,
    required this.saver,
    required this.previewDirectory,
    required this.onBack,
    required this.onDone,
  });

  final ScanDocument document;
  final DocumentStore store;
  final PageFlattener flattener;
  final ExportRun export;
  final FileSharer sharer;
  final DownloadsSaver saver;
  final Directory previewDirectory;
  final VoidCallback onBack;

  /// Called after a save, or a share where the user picked an app.
  final ValueChanged<ExportDone> onDone;

  @override
  State<ReviewExportScreen> createState() => _ReviewExportScreenState();
}

class _ReviewExportScreenState extends State<ReviewExportScreen> {
  late ScanDocument _document = widget.document;
  late final _name = TextEditingController(text: widget.document.name);
  late final _flow = ExportFlow(
    export: widget.export,
    sharer: widget.sharer,
    saver: widget.saver,
    onDone: widget.onDone,
  )..addListener(() => setState(() {}));
  var _format = ExportFormat.pdf;

  /// True while a page-size save is in flight, so no export can start on a size the store may refuse.
  var _savingSize = false;

  bool get _busy => _flow.busy || _savingSize;

  @override
  void dispose() {
    _flow.dispose();
    _name.dispose();
    super.dispose();
  }

  void _run(ExportDestination destination) => _flow.run(
    _document,
    fileName: _name.text,
    format: _format,
    destination: destination,
  );

  Future<void> _setPageSize(PageSizeChoice choice) async {
    _flow.dismissFailure();
    setState(() {
      _document = _document.setPageSize(choice);
      _savingSize = true;
    });
    try {
      final saved = await savePageSize(widget.store, _document, choice);
      if (mounted) setState(() => _document = saved);
    } on StateError {
      _flow.fail(
        'Could not save the page size. This document may have been deleted.',
        () => _setPageSize(choice),
      );
    } on FileSystemException {
      _flow.fail(
        'Could not save the page size. Check there is free space and try again.',
        () => _setPageSize(choice),
      );
    } finally {
      if (mounted) setState(() => _savingSize = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final pdf = _format == ExportFormat.pdf;
    return PopScope(
      canPop: !_busy,
      child: Scaffold(
        backgroundColor: AppColors.ground,
        body: SafeArea(
          child: Column(
            children: [
              Expanded(
                child: SingleChildScrollView(
                  child: Column(
                    children: [
                      _header(),
                      PagePreviewPager(
                        pages: _document.pages,
                        flattener: widget.flattener,
                        previewDirectory: widget.previewDirectory,
                      ),
                      Opacity(opacity: _busy ? 0.64 : 1, child: _settings()),
                    ],
                  ),
                ),
              ),
              ...switch (_flow.phase) {
                ExportIdle() => const <Widget>[],
                final ExportWorking w => [
                  _progress(
                    w.page == 0
                        ? 'Getting ready'
                        : 'Preparing page ${w.page} of ${w.pageCount}',
                    w.page / w.pageCount,
                    w.cancellation.cancel,
                  ),
                ],
                ExportSending(:final destination) => [
                  _progress(switch (destination) {
                    ExportDestination.shared => 'Opening the share sheet',
                    ExportDestination.downloads => 'Saving to Downloads',
                  }, 1),
                ],
                final ExportFailed f => [_failure(f)],
              },
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  AppSpace.s16,
                  AppSpace.s16,
                  AppSpace.s16,
                  AppSpace.s32,
                ),
                child: _actions(pdf),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// Save beside Share, stacked when the bar is too narrow for the text size.
  Widget _actions(bool pdf) {
    final save = TintButton(
      label: 'Save',
      icon: Icons.download_rounded,
      onPressed: _busy ? null : () => _run(ExportDestination.downloads),
    );
    final share = PrimaryButton(
      label: pdf ? 'Share PDF' : 'Share images',
      icon: Icons.share_outlined,
      onPressed: _busy ? null : () => _run(ExportDestination.shared),
    );
    return LayoutBuilder(
      builder: (context, box) {
        final scale = MediaQuery.textScalerOf(context).scale(1);
        if (box.maxWidth / scale >= _barOneRowWidth) {
          return Row(
            spacing: AppSpace.s12,
            children: [
              save,
              Expanded(child: share),
            ],
          );
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: AppSpace.s12,
          children: [save, share],
        );
      },
    );
  }

  Widget _header() {
    final n = _document.pages.length;
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpace.s16,
        AppSpace.s16,
        AppSpace.s16,
        AppSpace.s24,
      ),
      child: Row(
        spacing: AppSpace.s12,
        children: [
          SquareIconButton(
            icon: Icons.chevron_left,
            semanticLabel: 'Back to document',
            onPressed: _busy ? null : widget.onBack,
          ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: AppSpace.s4,
              children: [
                Text(
                  'Looks good?',
                  style: AppType.title.copyWith(color: AppColors.ink),
                ),
                Text(
                  n == 1
                      ? 'Check your page before sending'
                      : 'Swipe through all $n pages before sending',
                  style: AppType.caption.copyWith(color: AppColors.inkMuted),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// Side by side only where "Images" and the page size fit, measured with the real font from 320 to 412 px; a custom size always stacks.
  bool _roomy(BuildContext context) => switch (_document.pageSize) {
    FixedPageSize(size: CustomPageSize()) => false,
    _ =>
      MediaQuery.textScalerOf(context).scale(14) <= 17 &&
          MediaQuery.sizeOf(context).width >= 360,
  };

  Widget _share({required Widget child}) =>
      _roomy(context) ? Expanded(child: child) : child;

  void _setFormat(ExportFormat format) {
    _flow.dismissFailure();
    setState(() => _format = format);
  }

  Widget _settings() {
    return Container(
      margin: const EdgeInsets.fromLTRB(
        AppSpace.s16,
        AppSpace.s24,
        AppSpace.s16,
        0,
      ),
      padding: const EdgeInsets.all(AppSpace.s24),
      decoration: const BoxDecoration(
        color: AppColors.surface,
        borderRadius: AppRadius.r24,
        boxShadow: AppShadows.card,
      ),
      child: Column(
        spacing: AppSpace.s24,
        children: [
          _labelled('File name', _fileName()),
          Flex(
            direction: _roomy(context) ? Axis.horizontal : Axis.vertical,
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: _roomy(context) ? AppSpace.s12 : AppSpace.s24,
            children: [
              _share(
                child: _labelled(
                  'Send as',
                  SegmentedTrack<ExportFormat>(
                    options: ExportFormat.values,
                    selected: _format,
                    labelOf: (f) => switch (f) {
                      ExportFormat.pdf => 'PDF',
                      ExportFormat.images => 'Images',
                    },
                    onSelected: _busy ? null : _setFormat,
                  ),
                ),
              ),
              _share(
                child: _labelled(
                  'Page size',
                  PageSizeField(
                    value: _document.pageSize,
                    onChanged: _busy ? null : _setPageSize,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _labelled(String label, Widget child) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    spacing: AppSpace.s8,
    children: [
      Text(label, style: AppType.caption.copyWith(color: AppColors.inkMuted)),
      child,
    ],
  );

  Widget _fileName() {
    return Container(
      constraints: const BoxConstraints(minHeight: 48),
      padding: const EdgeInsets.symmetric(horizontal: AppSpace.s16),
      decoration: const BoxDecoration(
        color: AppColors.ground,
        borderRadius: AppRadius.r12,
      ),
      child: Row(
        children: [
          Expanded(
            child: Semantics(
              label: 'File name',
              child: ValueListenableBuilder(
                valueListenable: _name,
                builder: (context, name, _) => TextField(
                  controller: _name,
                  enabled: !_busy,
                  onChanged: (_) => _flow.dismissFailure(),
                  style: AppType.title.copyWith(color: AppColors.ink),
                  // An empty-only hint, so its second line at large text never holds a typed name's height.
                  decoration: InputDecoration(
                    hintText: name.text.isEmpty ? 'File name' : null,
                    hintMaxLines: 2,
                    isCollapsed: true,
                    border: InputBorder.none,
                    contentPadding: const EdgeInsets.symmetric(
                      vertical: AppSpace.s12,
                    ),
                  ),
                ),
              ),
            ),
          ),
          Text(
            _format == ExportFormat.pdf ? '.pdf' : '.jpg',
            style: AppType.body.copyWith(color: AppColors.inkMuted),
          ),
        ],
      ),
    );
  }

  /// Without [cancel] the step cannot be stopped and no Cancel is shown.
  Widget _progress(String label, double value, [VoidCallback? cancel]) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpace.s16,
        AppSpace.s16,
        AppSpace.s16,
        0,
      ),
      child: Column(
        spacing: AppSpace.s8,
        children: [
          Row(
            children: [
              Expanded(
                child: Semantics(
                  liveRegion: true,
                  child: Text(
                    label,
                    style: AppType.label.copyWith(color: AppColors.ink),
                  ),
                ),
              ),
              if (cancel != null)
                TextButton(onPressed: cancel, child: const Text('Cancel')),
            ],
          ),
          LinearProgressIndicator(
            value: value,
            color: AppColors.accent,
            backgroundColor: AppColors.accentTint,
            borderRadius: AppRadius.r12,
          ),
        ],
      ),
    );
  }

  Widget _failure(ExportFailed f) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpace.s16,
        AppSpace.s16,
        AppSpace.s16,
        0,
      ),
      child: Row(
        spacing: AppSpace.s12,
        children: [
          Expanded(
            child: Text(
              f.message,
              style: AppType.bodySmall.copyWith(color: AppColors.danger),
            ),
          ),
          TextButton(onPressed: f.retry, child: const Text('Try again')),
        ],
      ),
    );
  }
}
