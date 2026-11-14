import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

/// A header, pages and tools stacked [height] tall with the pages filling the middle, or, when under [minPages] of height is left for the pages, all three at their own height for a scroll view around them.
class FitOrScroll extends MultiChildRenderObjectWidget {
  FitOrScroll({
    super.key,
    required this.height,
    required this.minPages,
    required Widget header,
    required Widget pages,
    required Widget tools,
  }) : super(children: [header, pages, tools]);

  /// The height on screen, which is the height of the scroll view around this.
  final double height;

  /// The least height of pages that must show between the header and the tools.
  final double minPages;

  @override
  RenderFitOrScroll createRenderObject(BuildContext context) =>
      RenderFitOrScroll(height: height, minPages: minPages);

  @override
  void updateRenderObject(
    BuildContext context,
    RenderFitOrScroll renderObject,
  ) {
    renderObject
      ..height = height
      ..minPages = minPages;
  }
}

class _Slot extends ContainerBoxParentData<RenderBox> {}

/// Lays out the three children of a [FitOrScroll] from their measured heights.
class RenderFitOrScroll extends RenderBox
    with
        ContainerRenderObjectMixin<RenderBox, _Slot>,
        RenderBoxContainerDefaultsMixin<RenderBox, _Slot> {
  RenderFitOrScroll({required double height, required double minPages})
    : _height = height,
      _minPages = minPages;

  double _height;
  set height(double value) {
    if (value == _height) return;
    _height = value;
    markNeedsLayout();
  }

  double _minPages;
  set minPages(double value) {
    if (value == _minPages) return;
    _minPages = value;
    markNeedsLayout();
  }

  /// Whether the last layout fitted [height], so nothing around this scrolls.
  bool get fits => size.height <= _height;

  @override
  void setupParentData(RenderBox child) {
    if (child.parentData is! _Slot) child.parentData = _Slot();
  }

  @override
  void performLayout() {
    final width = BoxConstraints.tightFor(width: constraints.maxWidth);
    final header = firstChild!;
    final pages = childAfter(header)!;
    final tools = lastChild!;
    header.layout(width, parentUsesSize: true);
    tools.layout(width, parentUsesSize: true);
    final room = _height - header.size.height - tools.size.height;
    final fits = room >= _minPages;
    pages.layout(
      fits ? width.tighten(height: room) : width,
      parentUsesSize: true,
    );
    var top = 0.0;
    for (final child in [header, pages, tools]) {
      (child.parentData! as _Slot).offset = Offset(0, top);
      top += child.size.height;
    }
    size = constraints.constrain(Size(constraints.maxWidth, top));
  }

  @override
  void paint(PaintingContext context, Offset offset) =>
      defaultPaint(context, offset);

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) =>
      defaultHitTestChildren(result, position: position);
}
