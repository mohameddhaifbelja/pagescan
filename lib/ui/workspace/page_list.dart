import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/model/doc_page.dart';
import '../../core/model/page_size.dart';
import '../../imaging/image_header.dart';
import '../theme/tokens.dart';
import '../widgets/paper_thumbnail.dart';
import '../widgets/tap_surface.dart';
import 'page_grid.dart';
import 'preview_cache.dart';

/// The widest a page shows, so a tablet shows a page, not a poster.
const maxPageWidth = 600.0;

/// Height over width of a page whose image cannot be read: A4.
const _unknownRatio = math.sqrt2;

/// The header, then every page one below the other at full width and its own aspect, built only as it scrolls into view.
class PageList extends StatefulWidget {
  const PageList({
    super.key,
    required this.header,
    required this.pages,
    required this.selectedId,
    required this.previews,
    required this.onTap,
    required this.onTapOutside,
    required this.footer,
    this.bottomInset = 0,
    required this.onDoubleTap,
    this.revealId,
    this.onRevealed,
  });

  final Widget header;
  final List<DocPage> pages;
  final String? selectedId;
  final PreviewCache previews;
  final ValueChanged<String> onTap;

  /// A tap anywhere but on a page or a button.
  final VoidCallback onTapOutside;

  /// Shown after the last page.
  final Widget footer;

  /// Space kept free under the footer, for a message laid over the list's end.
  final double bottomInset;

  /// A double tap on page [pageId], to zoom it.
  final ValueChanged<String> onDoubleTap;

  /// A page to scroll into view; [onRevealed] follows once it shows.
  final String? revealId;
  final VoidCallback? onRevealed;

  @override
  State<PageList> createState() => _PageListState();
}

class _PageListState extends State<PageList> {
  /// Pixel sizes read from the flat files' headers, by flat path; a new flat image has a new path.
  final _sizes = <String, PixelSize?>{};
  final _scroll = ScrollController();
  final _headerKey = GlobalKey();

  /// The reveal under way, so a rebuild does not start it again.
  String? _revealing;

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  /// Height of page [index] in the list, gap below included, for pictures [picture] wide.
  double _extent(int index, double picture) =>
      picture * _ratio(widget.pages[index]) + 2 * AppSpace.s8 + AppSpace.s16;

  /// Scrolls so page [id] starts at the top, or as near as the list's end allows.
  Future<void> _reveal(String id, double picture) async {
    final index = widget.pages.indexWhere((p) => p.id == id);
    final header = _headerKey.currentContext?.size?.height;
    if (index != -1 && header != null && _scroll.hasClients) {
      var top = header;
      for (var i = 0; i < index; i++) {
        top += _extent(i, picture);
      }
      await _scroll.animateTo(
        math.min(top, _scroll.position.maxScrollExtent),
        duration: const Duration(milliseconds: 250),
        curve: Curves.easeOut,
      );
    }
    if (!mounted) return;
    _revealing = null;
    widget.onRevealed?.call();
  }

  /// Height over width of [page] as shown, turns included.
  double _ratio(DocPage page) {
    final size = _sizes.putIfAbsent(
      page.flatPath,
      () => readPixelSize(page.flatPath),
    );
    if (size == null || size.width == 0 || size.height == 0) {
      return _unknownRatio;
    }
    final ratio = size.height / size.width;
    return page.quarterTurns.isOdd ? 1 / ratio : ratio;
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final side = math.max(AppSpace.s16, (box.maxWidth - maxPageWidth) / 2);
      final width = box.maxWidth - 2 * side;
      final picture = width - 2 * AppSpace.s8;
      final decodeWidth = (picture * MediaQuery.devicePixelRatioOf(context))
          .ceil();
      final reveal = widget.revealId;
      if (reveal != null && reveal != _revealing) {
        _revealing = reveal;
        WidgetsBinding.instance.addPostFrameCallback(
          (_) => _reveal(reveal, picture),
        );
      }
      return GestureDetector(
        onTap: widget.onTapOutside,
        excludeFromSemantics: true,
        child: CustomScrollView(
          key: const PageStorageKey('pages'),
          controller: _scroll,
          slivers: [
            SliverToBoxAdapter(
              child: KeyedSubtree(key: _headerKey, child: widget.header),
            ),
            SliverPadding(
              padding: EdgeInsets.fromLTRB(side, 0, side, AppSpace.s16),
              sliver: SliverVariedExtentList.builder(
                itemCount: widget.pages.length,
                itemExtentBuilder: (i, _) =>
                    i < widget.pages.length ? _extent(i, picture) : null,
                itemBuilder: (context, i) => Padding(
                  padding: const EdgeInsets.only(bottom: AppSpace.s16),
                  child: _page(i, decodeWidth),
                ),
              ),
            ),
            SliverPadding(
              padding: EdgeInsets.fromLTRB(
                side,
                0,
                side,
                AppSpace.s16 + widget.bottomInset,
              ),
              sliver: SliverToBoxAdapter(child: widget.footer),
            ),
          ],
        ),
      );
    },
  );

  Widget _page(int index, int decodeWidth) {
    final page = widget.pages[index];
    final selected = page.id == widget.selectedId;
    final count = widget.pages.length;
    return Stack(
      children: [
        Positioned.fill(
          child: TapSurface(
            key: ValueKey('page-${page.id}'),
            decoration: const BoxDecoration(borderRadius: AppRadius.r16),
            semanticLabel: 'Page ${index + 1} of $count',
            selected: selected,
            excludeSemantics: true,
            onPressed: () => widget.onTap(page.id),
            onDoubleTap: () => widget.onDoubleTap(page.id),
            child: PaperThumbnail(
              selected: selected,
              child: SizedBox.expand(
                child: PagePreview(
                  page: page,
                  previews: widget.previews,
                  decodeWidth: decodeWidth,
                ),
              ),
            ),
          ),
        ),
        Positioned(
          right: AppSpace.s16,
          bottom: AppSpace.s16,
          child: IgnorePointer(
            child: ExcludeSemantics(
              child: _PageNumber('${index + 1} / $count', selected: selected),
            ),
          ),
        ),
      ],
    );
  }
}

/// The "n / N" tag on a page, in accent when the page is selected.
class _PageNumber extends StatelessWidget {
  const _PageNumber(this.text, {required this.selected});

  final String text;
  final bool selected;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      color: selected ? AppColors.accent : AppColors.ink.withValues(alpha: .7),
      borderRadius: AppRadius.r16,
    ),
    child: Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpace.s8,
        vertical: AppSpace.s4,
      ),
      child: Text(
        text,
        style: AppType.captionStrong.copyWith(color: AppColors.onDark),
      ),
    ),
  );
}
