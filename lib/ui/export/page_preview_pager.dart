import 'dart:io';

import 'package:flutter/material.dart';

import '../../core/model/doc_page.dart';
import '../../core/page_flattener.dart';
import '../../flatten/raster_io.dart';
import '../theme/tokens.dart';
import '../widgets/paper_lines.dart';

/// A swipeable row of the pages as they will be exported, with page dots.
class PagePreviewPager extends StatefulWidget {
  const PagePreviewPager({
    super.key,
    required this.pages,
    required this.flattener,
    required this.previewDirectory,
  });

  final List<DocPage> pages;
  final PageFlattener flattener;

  /// Holds this pager's own temporary folder of renders, deleted on dispose.
  final Directory previewDirectory;

  /// Beyond this many pages the dots give way to "Page 3 of 24".
  static const maxDots = 12;

  @override
  State<PagePreviewPager> createState() => _PagePreviewPagerState();
}

class _PagePreviewPagerState extends State<PagePreviewPager> {
  final _controller = PageController(viewportFraction: 0.6);
  final _renders = <String, Future<String>>{};
  late final Directory _folder = widget.previewDirectory.createTempSync(
    'preview-',
  );
  var _current = 0;

  @override
  void initState() {
    super.initState();
    _controller.addListener(_follow);
  }

  /// Without end padding the last page never scrolls to the leading edge, so the end of the row counts as the last page.
  void _follow() {
    final position = _controller.position;
    final current = position.pixels >= position.maxScrollExtent - 1
        ? widget.pages.length - 1
        : _controller.page!.round();
    if (current != _current) setState(() => _current = current);
  }

  @override
  void dispose() {
    _controller.dispose();
    try {
      _folder.deleteSync(recursive: true);
    } on FileSystemException catch (e) {
      // The folder lives in a temp directory the platform may already have cleared.
      debugPrint('Preview folder not deleted: ${_describe(e)}');
    }
    super.dispose();
  }

  /// One render per page, filter and rotation, kept while the pager lives.
  Future<String> _render(DocPage page, int maxDimension) {
    final key = '${page.id}-${page.filter.name}-${page.quarterTurns}';
    return _renders.putIfAbsent(key, () async {
      final path = '${_folder.path}/$key.jpg';
      try {
        await widget.flattener.render(
          flatPath: page.flatPath,
          filter: page.filter,
          quarterTurns: page.quarterTurns,
          outputPath: path,
          maxDimension: maxDimension,
        );
      } on Exception catch (e) {
        // Boundary guard: each PageFlattener fails with its own exception types; the card keeps its placeholder.
        // A render queued behind others can end after dispose deleted its folder; nobody waits for it then.
        if (mounted) debugPrint('Preview failed: ${_describe(e)}');
        rethrow;
      }
      return path;
    });
  }

  @override
  Widget build(BuildContext context) {
    final pages = widget.pages;
    return Column(
      spacing: AppSpace.s32,
      children: [
        Padding(
          padding: const EdgeInsets.only(left: AppSpace.s24),
          child: SizedBox(
            height: 280,
            child: PageView.builder(
              controller: _controller,
              padEnds: false,
              clipBehavior: Clip.none,
              itemCount: pages.length,
              itemBuilder: (_, i) => Padding(
                padding: const EdgeInsets.only(right: AppSpace.s16),
                child: Semantics(
                  label: 'Page ${i + 1} of ${pages.length}',
                  image: true,
                  child: _card(pages[i]),
                ),
              ),
            ),
          ),
        ),
        if (pages.length <= PagePreviewPager.maxDots)
          _dots(pages.length)
        else
          Text(
            'Page ${_current + 1} of ${pages.length}',
            style: AppType.caption.copyWith(color: AppColors.inkMuted),
          ),
      ],
    );
  }

  Widget _card(DocPage page) {
    return DecoratedBox(
      decoration: const BoxDecoration(
        color: AppColors.surface,
        borderRadius: AppRadius.r16,
        boxShadow: AppShadows.raised,
      ),
      child: Padding(
        padding: const EdgeInsets.all(AppSpace.s12),
        child: LayoutBuilder(
          builder: (context, box) => FutureBuilder(
            future: _render(
              page,
              // The card's height is fixed; its width follows the window, so it must not set the size.
              (box.maxHeight * MediaQuery.devicePixelRatioOf(context)).ceil(),
            ),
            builder: (_, render) => switch (render.data) {
              final path? => Image.file(
                File(path),
                fit: BoxFit.contain,
                cacheWidth: 480,
                frameBuilder: (_, image, frame, _) =>
                    frame == null ? const PaperLines() : image,
                errorBuilder: (_, _, _) => const PaperLines(),
              ),
              null => const PaperLines(),
            },
          ),
        ),
      ),
    );
  }

  Widget _dots(int count) {
    return ExcludeSemantics(
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        spacing: AppSpace.s8,
        children: [
          for (var i = 0; i < count; i++)
            AnimatedContainer(
              key: ValueKey('dot-$i'),
              duration: const Duration(milliseconds: 200),
              width: i == _current ? AppSpace.s24 : AppSpace.s8,
              height: AppSpace.s8,
              decoration: BoxDecoration(
                color: i == _current
                    ? AppColors.accent
                    : AppColors.ink.withValues(alpha: 0.16),
                borderRadius: BorderRadius.circular(AppSpace.s4),
              ),
            ),
        ],
      ),
    );
  }
}

/// The error's type, with an OS error code or flatten reason; never its message, which holds file paths.
String _describe(Exception error) => switch (error) {
  FileSystemException(:final osError?) =>
    '${error.runtimeType} (errno ${osError.errorCode})',
  FlattenException(:final reason) => '${error.runtimeType} (${reason.name})',
  _ => '${error.runtimeType}',
};
