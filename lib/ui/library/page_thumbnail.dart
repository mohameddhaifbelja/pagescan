import 'dart:io';

import 'package:flutter/material.dart';

import '../../core/model/doc_page.dart';
import '../theme/tokens.dart';
import '../workspace/preview_cache.dart';

const _paperEdge = Border.fromBorderSide(BorderSide(color: AppColors.inkTint));

/// A page's image, upright, shaped like the page and decoded no larger than it is shown.
class PageThumbnail extends StatefulWidget {
  const PageThumbnail({super.key, required this.page, this.previews});

  /// The page to show; null shows the [PaperPlaceholder].
  final DocPage? page;

  /// Renders the page with its filter and turns when set; otherwise the unfiltered flat page is shown, turned.
  final PreviewCache? previews;

  @override
  State<PageThumbnail> createState() => _PageThumbnailState();
}

class _PageThumbnailState extends State<PageThumbnail> {
  /// The rendered preview, already filtered and turned.
  File? _preview;
  var _generation = 0;

  @override
  void initState() {
    super.initState();
    _start();
  }

  @override
  void didUpdateWidget(PageThumbnail old) {
    super.didUpdateWidget(old);
    final (a, b) = (old.page, widget.page);
    if (old.previews != widget.previews ||
        a?.id != b?.id ||
        a?.flatPath != b?.flatPath ||
        a?.filter != b?.filter ||
        a?.quarterTurns != b?.quarterTurns) {
      _start();
    }
  }

  void _start() {
    final generation = ++_generation;
    _preview = null;
    final (page, previews) = (widget.page, widget.previews);
    if (page == null || previews == null) return;
    try {
      _preview = previews.cached(page);
    } on FileSystemException {
      return;
    }
    if (_preview != null) return;
    previews.render(page).then(
      (file) {
        if (mounted && generation == _generation) {
          setState(() => _preview = file);
        }
      },
      onError: (Object error, StackTrace stack) => FlutterError.reportError(
        FlutterErrorDetails(exception: error, stack: stack, library: 'library'),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final page = widget.page;
    if (page == null) return const PaperPlaceholder();
    final preview = _preview;
    return preview != null
        ? _framed(preview, 0)
        : _framed(File(page.flatPath), page.quarterTurns);
  }

  Widget _framed(File file, int quarterTurns) {
    final dpr = MediaQuery.devicePixelRatioOf(context);
    return LayoutBuilder(
      builder: (context, box) {
        final sideways = quarterTurns.isOdd;
        final width = sideways ? box.maxHeight : box.maxWidth;
        final height = sideways ? box.maxWidth : box.maxHeight;
        return Center(
          child: RotatedBox(
            quarterTurns: quarterTurns,
            child: DecoratedBox(
              position: DecorationPosition.foreground,
              decoration: const BoxDecoration(border: _paperEdge),
              child: Image(
                image: ResizeImage(
                  FileImage(file, scale: dpr),
                  width: (width * dpr).round(),
                  height: (height * dpr).round(),
                  policy: ResizeImagePolicy.fit,
                ),
                excludeFromSemantics: true,
                errorBuilder: (_, _, _) => const PaperPlaceholder(),
              ),
            ),
          ),
        );
      },
    );
  }
}

/// A blank ruled sheet standing in for a page that has no image to show.
class PaperPlaceholder extends StatelessWidget {
  const PaperPlaceholder({super.key});

  @override
  Widget build(BuildContext context) {
    return const Center(
      child: AspectRatio(
        aspectRatio: 1 / 1.414,
        child: RuledPaper(
          margin: EdgeInsets.symmetric(
            horizontal: AppSpace.s8,
            vertical: AppSpace.s12,
          ),
        ),
      ),
    );
  }
}

/// A white sheet with grey ruled lines inside [margin], as drawn in the mockups.
class RuledPaper extends StatelessWidget {
  const RuledPaper({
    super.key,
    required this.margin,
    this.decoration = const BoxDecoration(
      color: AppColors.surface,
      border: _paperEdge,
    ),
  });

  final EdgeInsets margin;
  final BoxDecoration decoration;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: decoration,
      child: CustomPaint(painter: _RulesPainter(margin)),
    );
  }
}

class _RulesPainter extends CustomPainter {
  _RulesPainter(this.margin);

  final EdgeInsets margin;

  static final _ink = Paint()..color = AppColors.ink.withValues(alpha: 0.16);

  @override
  void paint(Canvas canvas, Size size) {
    final area = margin.deflateRect(Offset.zero & size);
    for (var y = area.top; y + 2 <= area.bottom; y += AppSpace.s12) {
      canvas.drawRect(Rect.fromLTWH(area.left, y, area.width, 2), _ink);
    }
  }

  @override
  bool shouldRepaint(_RulesPainter old) => old.margin != margin;
}
