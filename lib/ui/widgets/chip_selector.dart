import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../theme/tokens.dart';
import 'tap_surface.dart';

/// Equal-width chips picking exactly one of [options], in as few even rows as the widest label allows.
class ChipSelector<T> extends StatelessWidget {
  const ChipSelector({
    super.key,
    required this.options,
    required this.selected,
    required this.labelOf,
    required this.onSelected,
    this.tone = AppTone.light,
  });

  final List<T> options;
  final T selected;
  final String Function(T option) labelOf;
  final ValueChanged<T> onSelected;
  final AppTone tone;

  static const _padding = AppSpace.s4;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, box) {
        final (fit, gap) = _fit(context, box.maxWidth);
        final perRow = (options.length / (options.length / fit).ceil()).ceil();
        return Column(
          mainAxisSize: MainAxisSize.min,
          spacing: AppSpace.s8,
          children: [
            for (var start = 0; start < options.length; start += perRow)
              Row(
                spacing: gap,
                children: [
                  for (var i = start; i < start + perRow; i++)
                    Expanded(
                      child: i < options.length
                          ? _chip(options[i])
                          : const SizedBox(),
                    ),
                ],
              ),
          ],
        );
      },
    );
  }

  /// The most chips per row, and the gap between them, that leave the widest label whole; a tighter gap is tried before wrapping.
  (int, double) _fit(BuildContext context, double width) {
    final style = DefaultTextStyle.of(context).style.merge(AppType.label);
    final scaler = MediaQuery.textScalerOf(context);
    final chip =
        options
            .map((option) => _labelWidth(labelOf(option), style, scaler))
            .reduce(math.max) +
        2 * _padding;
    for (var n = options.length; n > 1; n--) {
      for (final gap in const [AppSpace.s8, AppSpace.s4]) {
        if (n * chip + (n - 1) * gap <= width) return (n, gap);
      }
    }
    return (1, AppSpace.s8);
  }

  static double _labelWidth(String label, TextStyle style, TextScaler scaler) {
    final painter = TextPainter(
      text: TextSpan(text: label, style: style),
      textDirection: TextDirection.ltr,
      textScaler: scaler,
      maxLines: 1,
    )..layout();
    final width = painter.width;
    painter.dispose();
    return width;
  }

  Widget _chip(T option) {
    final on = option == selected;
    final style = on ? AppType.label : AppType.bodySmall;
    return SizedBox(
      height: 48,
      child: TapSurface(
        decoration: BoxDecoration(
          color: on ? tone.selectedFill : tone.idleFill,
          borderRadius: AppRadius.r12,
        ),
        selected: on,
        onPressed: () => onSelected(option),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: _padding),
          child: Center(
            child: Text(
              labelOf(option),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: style.copyWith(
                color: on ? tone.selectedText : tone.idleText,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
