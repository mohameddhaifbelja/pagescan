import 'dart:io';

import 'package:flutter/material.dart';

import '../../core/model/doc_page.dart';
import '../theme/tokens.dart';

const _paperEdge = Border.fromBorderSide(BorderSide(color: AppColors.inkTint));

/// A page's flattened image, upright, shaped like the page and decoded no larger than it is shown.
class PageThumbnail extends StatelessWidget {
  const PageThumbnail({super.key, required this.page});

  /// The page to show; null shows the [PaperPlaceholder].
  final DocPage? page;

  @override
  Widget build(BuildContext context) {
    final page = this.page;
    if (page == null) return const PaperPlaceholder();
    final dpr = MediaQuery.devicePixelRatioOf(context);
    return LayoutBuilder(
      builder: (context, box) {
        final sideways = page.quarterTurns.isOdd;
        final width = sideways ? box.maxHeight : box.maxWidth;
        final height = sideways ? box.maxWidth : box.maxHeight;
        return Center(
          child: RotatedBox(
            quarterTurns: page.quarterTurns,
            child: DecoratedBox(
              position: DecorationPosition.foreground,
              decoration: const BoxDecoration(border: _paperEdge),
              // shortcut: shows the unfiltered flat page; integration switches to the filtered preview.
              child: Image(
                image: ResizeImage(
                  FileImage(File(page.flatPath), scale: dpr),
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
