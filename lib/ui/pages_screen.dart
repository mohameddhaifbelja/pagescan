import 'dart:io';

import 'package:flutter/material.dart';

import '../core/model/page_size.dart';
import '../core/model/scan_filter.dart';
import '../core/model/scan_page.dart';
import '../export/pdf_export_exception.dart';
import '../session/scan_session.dart';
import 'export_sheet.dart';

/// Exports the session and returns the saved PDF's path; anything it throws is shown.
typedef ExportCallback =
    Future<String> Function({
      required int jpegQuality,
      required String fileName,
    });

/// The document's pages: reorder, delete, scan another, or export them as a PDF.
class PagesScreen extends StatefulWidget {
  const PagesScreen({
    super.key,
    required this.session,
    required this.onScan,
    this.onExport,
    required this.onDiscard,
  });

  final ScanSession session;

  /// Starts a capture; null disables the scan button.
  final VoidCallback? onScan;

  /// Null disables export.
  final ExportCallback? onExport;

  /// Called with a deleted page once its Undo is gone.
  final ValueChanged<ScanPage> onDiscard;

  @override
  State<PagesScreen> createState() => _PagesScreenState();
}

class _PagesScreenState extends State<PagesScreen> {
  bool _exporting = false;
  String? _error;

  ScanSession get _session => widget.session;

  Future<void> _export(ExportCallback onExport) async {
    final request = await showExportSheet(
      context,
      initialFileName: _defaultFileName(DateTime.now()),
    );
    if (request == null || !mounted) return;
    setState(() {
      _exporting = true;
      _error = null;
    });
    try {
      final pdfPath = await onExport(
        jpegQuality: request.jpegQuality,
        fileName: request.fileName,
      );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Saved ${pdfPath.split('/').last}')),
        );
      }
    } on PdfShareFailedException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (e) {
      // UI boundary: any Error left uncaught here would fail the export silently.
      if (mounted) setState(() => _error = 'Export failed: $e');
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  void _delete(int index) {
    final page = _session.pages[index];
    _session.remove(page.id);
    final onDiscard = widget.onDiscard;
    final messenger = ScaffoldMessenger.of(context)..hideCurrentSnackBar();
    messenger
        .showSnackBar(
          SnackBar(
            content: Text('Page ${index + 1} deleted'),
            persist: false,
            action: SnackBarAction(
              label: 'Undo',
              onPressed: () => _session
                ..add(page)
                ..move(
                  _session.pages.length - 1,
                  index.clamp(0, _session.pages.length - 1),
                ),
            ),
          ),
        )
        .closed
        .then((reason) {
          if (reason != SnackBarClosedReason.action) onDiscard(page);
        });
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: _session,
      builder: (context, _) {
        final onExport = widget.onExport;
        final canExport =
            onExport != null && !_exporting && _session.pages.isNotEmpty;
        return Scaffold(
          appBar: AppBar(
            title: const Text('pagescan'),
            actions: [
              IconButton(
                tooltip: 'Export PDF',
                icon: const Icon(Icons.picture_as_pdf_outlined),
                onPressed: canExport ? () => _export(onExport) : null,
              ),
            ],
            bottom: _exporting
                ? const PreferredSize(
                    preferredSize: Size.fromHeight(4),
                    child: LinearProgressIndicator(),
                  )
                : null,
          ),
          body: Column(
            children: [
              if (_error case final error?)
                _ErrorBar(
                  message: error,
                  onDismiss: () => setState(() => _error = null),
                ),
              Padding(
                padding: const EdgeInsets.all(16),
                child: Text('Page size: ${_pageSizeLabel(_session.pageSize)}'),
              ),
              Expanded(
                child: _session.pages.isEmpty
                    ? const _EmptyState()
                    : _PageList(
                        pages: _session.pages,
                        onMove: _session.move,
                        onDelete: _delete,
                        locked: _exporting,
                      ),
              ),
            ],
          ),
          floatingActionButton: FloatingActionButton.extended(
            onPressed: _exporting ? null : widget.onScan,
            icon: const Icon(Icons.document_scanner_outlined),
            label: const Text('Scan'),
          ),
        );
      },
    );
  }
}

class _PageList extends StatelessWidget {
  const _PageList({
    required this.pages,
    required this.onMove,
    required this.onDelete,
    required this.locked,
  });

  final List<ScanPage> pages;
  final void Function(int from, int to) onMove;
  final void Function(int index) onDelete;

  /// True while an export reads the pages' files: no deleting or reordering.
  final bool locked;

  @override
  Widget build(BuildContext context) {
    return ReorderableListView.builder(
      padding: const EdgeInsets.only(bottom: 88),
      itemCount: pages.length,
      buildDefaultDragHandles: !locked,
      // ReorderableListView reports the target index as if the item were still in place.
      onReorder: (from, to) => onMove(from, to > from ? to - 1 : to),
      itemBuilder: (context, i) => ListTile(
        key: ValueKey(pages[i].id),
        leading: _Thumbnail(path: pages[i].renderedPath),
        title: Text('Page ${i + 1}'),
        subtitle: Text(_filterLabel(pages[i].filter)),
        trailing: IconButton(
          tooltip: 'Delete page ${i + 1}',
          icon: const Icon(Icons.delete_outline),
          onPressed: locked ? null : () => onDelete(i),
        ),
      ),
    );
  }
}

class _Thumbnail extends StatelessWidget {
  const _Thumbnail({required this.path});

  final String? path;

  static const double _width = 40;
  static const double _height = 56;

  @override
  Widget build(BuildContext context) {
    final path = this.path;
    if (path == null) {
      return const SizedBox(
        width: _width,
        height: _height,
        child: Icon(Icons.hourglass_empty),
      );
    }
    return Image.file(
      File(path),
      width: _width,
      height: _height,
      fit: BoxFit.cover,
      cacheWidth: 120,
      errorBuilder: (_, _, _) => const SizedBox(
        width: _width,
        height: _height,
        child: Icon(Icons.broken_image_outlined),
      ),
    );
  }
}

class _ErrorBar extends StatelessWidget {
  const _ErrorBar({required this.message, required this.onDismiss});

  final String message;
  final VoidCallback onDismiss;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Material(
      color: colors.errorContainer,
      child: ListTile(
        leading: Icon(Icons.error_outline, color: colors.onErrorContainer),
        title: Text(message, style: TextStyle(color: colors.onErrorContainer)),
        trailing: IconButton(
          tooltip: 'Dismiss',
          icon: const Icon(Icons.close),
          onPressed: onDismiss,
        ),
      ),
    );
  }
}

class _EmptyState extends StatelessWidget {
  const _EmptyState();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            Icons.document_scanner_outlined,
            size: 64,
            color: theme.hintColor,
          ),
          const SizedBox(height: 16),
          Text('No pages yet', style: theme.textTheme.titleMedium),
          const SizedBox(height: 4),
          Text(
            'Tap Scan to capture a page.',
            style: theme.textTheme.bodyMedium,
          ),
        ],
      ),
    );
  }
}

String _defaultFileName(DateTime now) =>
    'Scan ${now.year}-${_twoDigits(now.month)}-${_twoDigits(now.day)} '
    '${_twoDigits(now.hour)}.${_twoDigits(now.minute)}.${_twoDigits(now.second)}';

String _twoDigits(int n) => n.toString().padLeft(2, '0');

String _pageSizeLabel(PageSize size) => switch (size) {
  A4() => 'A4',
  Letter() => 'Letter',
  CustomPageSize(:final widthMm, :final heightMm) =>
    '${_mm(widthMm)} x ${_mm(heightMm)} mm',
};

String _mm(double v) =>
    v == v.roundToDouble() ? v.toInt().toString() : v.toStringAsFixed(1);

String _filterLabel(ScanFilter filter) => switch (filter) {
  ScanFilter.original => 'Color',
  ScanFilter.enhance => 'Enhance',
  ScanFilter.grayscale => 'Grayscale',
  ScanFilter.blackWhite => 'Black & white',
};
