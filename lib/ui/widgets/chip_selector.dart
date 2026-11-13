import 'package:flutter/material.dart';

import '../theme/tokens.dart';
import 'tap_surface.dart';

/// A row of equal-width chips picking exactly one of [options].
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

  @override
  Widget build(BuildContext context) {
    return Row(
      spacing: AppSpace.s8,
      children: [for (final option in options) Expanded(child: _chip(option))],
    );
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
          padding: const EdgeInsets.symmetric(horizontal: AppSpace.s4),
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
