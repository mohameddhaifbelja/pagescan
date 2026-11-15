import 'dart:math' as math;

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

import '../workspace/fit_or_scroll.dart';

/// [body] scrolls above [bar], which stays at the bottom edge while the body keeps [minBody] px; with less room both scroll as one.
class PinnedBar extends StatelessWidget {
  const PinnedBar({
    super.key,
    required this.minBody,
    required this.body,
    required this.bar,
  });

  final double minBody;
  final Widget body;
  final Widget bar;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, box) => SingleChildScrollView(
        child: FitOrScroll(
          height: box.maxHeight,
          minPages: minBody,
          header: const SizedBox.shrink(),
          pages: SingleChildScrollView(primary: false, child: body),
          tools: bar,
        ),
      ),
    );
  }
}

/// [lead] at its own width beside [fill], which takes the rest; [fill] goes under [lead] when one of its words would no longer fit a line.
class FitRow extends MultiChildRenderObjectWidget {
  FitRow({
    super.key,
    required this.spacing,
    required Widget lead,
    required Widget fill,
  }) : super(children: [lead, fill]);

  final double spacing;

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderFitRow(spacing);

  @override
  void updateRenderObject(BuildContext context, RenderObject renderObject) {
    (renderObject as _RenderFitRow).spacing = spacing;
  }
}

class _Slot extends ContainerBoxParentData<RenderBox> {}

class _RenderFitRow extends RenderBox
    with
        ContainerRenderObjectMixin<RenderBox, _Slot>,
        RenderBoxContainerDefaultsMixin<RenderBox, _Slot> {
  _RenderFitRow(this._spacing);

  double _spacing;
  set spacing(double value) {
    if (value == _spacing) return;
    _spacing = value;
    markNeedsLayout();
  }

  @override
  void setupParentData(RenderBox child) {
    if (child.parentData is! _Slot) child.parentData = _Slot();
  }

  void _place(RenderBox child, double x, double y) =>
      (child.parentData! as _Slot).offset = Offset(x, y);

  @override
  void paint(PaintingContext context, Offset offset) =>
      defaultPaint(context, offset);

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) =>
      defaultHitTestChildren(result, position: position);

  @override
  void performLayout() {
    final lead = firstChild!;
    final fill = lastChild!;
    final width = constraints.maxWidth;
    final leadWidth = lead.getMaxIntrinsicWidth(double.infinity).ceilToDouble();
    final rest = width - leadWidth - _spacing;
    if (fill.getMinIntrinsicWidth(double.infinity) <= rest) {
      lead.layout(
        BoxConstraints.tightFor(width: leadWidth),
        parentUsesSize: true,
      );
      fill.layout(BoxConstraints.tightFor(width: rest), parentUsesSize: true);
      final height = math.max(lead.size.height, fill.size.height);
      _place(lead, 0, (height - lead.size.height) / 2);
      _place(fill, leadWidth + _spacing, (height - fill.size.height) / 2);
      size = Size(width, height);
    } else {
      final wide = BoxConstraints.tightFor(width: width);
      lead.layout(wide, parentUsesSize: true);
      fill.layout(wide, parentUsesSize: true);
      _place(lead, 0, 0);
      _place(fill, 0, lead.size.height + _spacing);
      size = Size(width, lead.size.height + _spacing + fill.size.height);
    }
  }
}
