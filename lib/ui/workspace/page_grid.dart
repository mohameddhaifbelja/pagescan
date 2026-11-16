import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';

import '../../core/model/doc_page.dart';
import '../theme/tokens.dart';
import '../widgets/large_text.dart';
import '../widgets/paper_thumbnail.dart';
import '../widgets/tap_surface.dart';
import 'preview_cache.dart';

/// Tile height over width, as in the mockup's 144 high tiles.
const _tileRatio = 1.3;

/// The width of one cell of a grid [width] wide.
double _cellWidth(BuildContext context, double width) {
  final columns = gridColumns(context, width, minCell: 58);
  return (width - (columns - 1) * AppSpace.s12) / columns;
}

/// The height of one page tile, without its caption, in a grid [width] wide.
double tileHeight(BuildContext context, double width) =>
    _cellWidth(context, width) * _tileRatio;

/// Up to three columns (fewer when a cell falls under 58 px of unscaled text) of numbered page previews to reorder by long-press drag, then the add tile.
class PageGrid extends StatelessWidget {
  const PageGrid({
    super.key,
    required this.pages,
    required this.selectedId,
    required this.previews,
    required this.onTap,
    required this.onMove,
    required this.onAdd,
  });

  final List<DocPage> pages;
  final String? selectedId;
  final PreviewCache previews;
  final ValueChanged<String> onTap;

  /// Moves page [pageId] in front of page [beforeId], or to the end when null.
  final void Function(String pageId, String? beforeId) onMove;
  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, box) {
        final width = _cellWidth(context, box.maxWidth);
        return Wrap(
          spacing: AppSpace.s12,
          runSpacing: AppSpace.s12,
          children: [
            for (final (i, page) in pages.indexed)
              _cell(width, _page(i, page, width), _number(i, page)),
            _cell(
              width,
              DragTarget<String>(
                onAcceptWithDetails: (drag) => onMove(drag.data, null),
                builder: (context, hovering, _) => _addTile(),
              ),
              _caption('Add page', strong: true),
            ),
          ],
        );
      },
    );
  }

  Widget _cell(double width, Widget tile, Widget caption) {
    return SizedBox(
      width: width,
      child: Column(
        spacing: AppSpace.s8,
        children: [
          SizedBox(height: width * _tileRatio, child: tile),
          caption,
        ],
      ),
    );
  }

  Widget _page(int index, DocPage page, double width) {
    final selected = page.id == selectedId;
    final tile = TapSurface(
      key: ValueKey('page-${page.id}'),
      decoration: const BoxDecoration(borderRadius: AppRadius.r16),
      semanticLabel: 'Page ${index + 1}',
      selected: selected,
      onPressed: () => onTap(page.id),
      child: Semantics(
        customSemanticsActions: _moveActions(index),
        child: ExcludeSemantics(
          child: PaperThumbnail(
            selected: selected,
            child: SizedBox.expand(
              child: PagePreview(
                page: page,
                previews: previews,
                decodeWidth: thumbnailWidth,
              ),
            ),
          ),
        ),
      ),
    );
    return DragTarget<String>(
      onWillAcceptWithDetails: (drag) => drag.data != page.id,
      onAcceptWithDetails: (drag) => _drop(drag.data, index),
      builder: (context, hovering, _) => LongPressDraggable<String>(
        data: page.id,
        feedback: SizedBox(
          width: width,
          height: width * _tileRatio,
          child: PaperThumbnail(
            selected: true,
            child: SizedBox.expand(
              child: PagePreview(
                page: page,
                previews: previews,
                decodeWidth: thumbnailWidth,
              ),
            ),
          ),
        ),
        childWhenDragging: Opacity(opacity: 0.32, child: tile),
        child: AnimatedScale(
          scale: hovering.isEmpty ? 1 : 0.92,
          duration: const Duration(milliseconds: 150),
          child: tile,
        ),
      ),
    );
  }

  /// The dropped page takes [target]'s place, pushing it towards where the page came from.
  void _drop(String dragged, int target) {
    final from = pages.indexWhere((p) => p.id == dragged);
    onMove(dragged, from < target ? _idAt(target + 1) : pages[target].id);
  }

  String? _idAt(int index) => index < pages.length ? pages[index].id : null;

  Map<CustomSemanticsAction, VoidCallback> _moveActions(int index) {
    final id = pages[index].id;
    return {
      if (index > 0)
        const CustomSemanticsAction(label: 'Move earlier'): () =>
            onMove(id, pages[index - 1].id),
      if (index < pages.length - 1)
        const CustomSemanticsAction(label: 'Move later'): () =>
            onMove(id, _idAt(index + 2)),
    };
  }

  Widget _number(int index, DocPage page) {
    final n = index + 1;
    return page.id == selectedId
        ? _caption('$n selected', strong: true)
        : _caption('$n');
  }

  Widget _addTile() {
    return TapSurface(
      decoration: BoxDecoration(
        color: AppColors.accentTint,
        borderRadius: AppRadius.r16,
        border: Border.all(color: AppColors.accentTintBorder),
      ),
      semanticLabel: selectedId == null
          ? 'Add a page at the end'
          : 'Add a page after the selected one',
      onPressed: onAdd,
      child: const Center(
        child: Icon(Icons.add, size: 32, color: AppColors.accent),
      ),
    );
  }

  Widget _caption(String text, {bool strong = false}) => ExcludeSemantics(
    child: Text(
      text,
      maxLines: 2,
      textAlign: TextAlign.center,
      overflow: TextOverflow.ellipsis,
      style: strong
          ? AppType.captionStrong.copyWith(color: AppColors.accent)
          : AppType.caption.copyWith(color: AppColors.inkMuted),
    ),
  );
}

/// [page] as it will export: the flat image, turned, until its filtered preview is ready.
class PagePreview extends StatefulWidget {
  const PagePreview({
    super.key,
    required this.page,
    required this.previews,
    required this.decodeWidth,
  });

  final DocPage page;
  final PreviewCache previews;

  /// The width in pixels the picture is decoded at: its width on screen, never the file's.
  final int decodeWidth;

  @override
  State<PagePreview> createState() => _PagePreviewState();
}

/// Decode width of a grid tile's picture, flat or preview.
const thumbnailWidth = 360;

class _PagePreviewState extends State<PagePreview> {
  File? _preview;
  var _failed = false;
  var _generation = 0;

  @override
  void initState() {
    super.initState();
    _start();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Decodes the flat picture now, so a later turn or filter change never shows the old preview turned again.
    precacheImage(
      ResizeImage(
        FileImage(File(widget.page.flatPath)),
        width: widget.decodeWidth,
      ),
      context,
      onError: (_, _) {},
    );
  }

  @override
  void didUpdateWidget(PagePreview old) {
    super.didUpdateWidget(old);
    final a = old.page;
    final b = widget.page;
    if (a.id != b.id ||
        a.flatPath != b.flatPath ||
        a.filter != b.filter ||
        a.quarterTurns != b.quarterTurns) {
      _start();
    }
  }

  void _start() {
    final generation = ++_generation;
    _failed = false;
    try {
      _preview = widget.previews.cached(widget.page);
    } on FileSystemException {
      _preview = null;
    }
    if (_preview != null) return;
    Future.sync(() => widget.previews.render(widget.page)).then(
      (file) {
        if (mounted && generation == _generation) {
          setState(() => _preview = file);
        }
      },
      onError: (Object error, StackTrace stack) {
        FlutterError.reportError(
          FlutterErrorDetails(exception: error, stack: stack),
        );
        if (mounted && generation == _generation) {
          setState(() => _failed = true);
        }
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final preview = _preview;
    if (_failed) return const _Unavailable();
    // One tree for flat and preview, so the image keeps its last picture until the next one is decoded.
    return RotatedBox(
      quarterTurns: preview == null ? widget.page.quarterTurns : 0,
      child: Image.file(
        preview ?? File(widget.page.flatPath),
        fit: BoxFit.contain,
        cacheWidth: widget.decodeWidth,
        gaplessPlayback: true,
        errorBuilder: (context, error, stack) => const _Unavailable(),
      ),
    );
  }
}

class _Unavailable extends StatelessWidget {
  const _Unavailable();

  @override
  Widget build(BuildContext context) => const Center(
    child: Icon(Icons.broken_image_outlined, color: AppColors.inkMuted),
  );
}
