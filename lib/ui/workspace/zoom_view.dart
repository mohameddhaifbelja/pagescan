import 'package:flutter/material.dart';

import '../../core/model/doc_page.dart';
import '../theme/tokens.dart';
import '../widgets/square_icon_button.dart';
import 'page_grid.dart';
import 'preview_cache.dart';

/// Decode width of a zoomed page: the size previews are rendered at, about one and a half phone screens wide.
const zoomDecodeWidth = PreviewCache.maxDimension;

/// One page full screen, to pinch from 1x to 5x and pan; the close button or system back returns.
class ZoomView extends StatelessWidget {
  const ZoomView({super.key, required this.page, required this.previews});

  final DocPage page;
  final PreviewCache previews;

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: AppColors.darkGround,
    body: Stack(
      children: [
        Positioned.fill(
          child: InteractiveViewer(
            minScale: 1,
            maxScale: 5,
            child: Center(
              child: PagePreview(
                page: page,
                previews: previews,
                decodeWidth: zoomDecodeWidth,
              ),
            ),
          ),
        ),
        SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(AppSpace.s16),
            child: SquareIconButton(
              icon: Icons.close,
              semanticLabel: 'Close',
              tone: AppTone.dark,
              onPressed: () => Navigator.pop(context),
            ),
          ),
        ),
      ],
    ),
  );
}
