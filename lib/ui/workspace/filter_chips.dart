import 'package:flutter/material.dart';

import '../../core/model/scan_filter.dart';
import '../theme/tokens.dart';
import '../widgets/tap_surface.dart';
import 'large_text.dart';

const _labels = {
  ScanFilter.original: 'Original',
  ScanFilter.enhance: 'Enhance',
  ScanFilter.grayscale: 'Gray',
  ScanFilter.blackWhite: 'B&W',
};

/// The four filters as chips: one tight row so every label fits 288 wide, two rows of two at large text.
class FilterChips extends StatelessWidget {
  const FilterChips({
    super.key,
    required this.selected,
    required this.onSelected,
  });

  final ScanFilter selected;
  final ValueChanged<ScanFilter> onSelected;

  @override
  Widget build(BuildContext context) {
    const all = ScanFilter.values;
    final rows = isLargeText(context)
        ? [all.sublist(0, 2), all.sublist(2)]
        : [all];
    return Column(
      spacing: AppSpace.s8,
      children: [
        for (final row in rows)
          Row(
            spacing: AppSpace.s4,
            children: [for (final f in row) Expanded(child: _chip(f))],
          ),
      ],
    );
  }

  Widget _chip(ScanFilter filter) {
    const tone = AppTone.light;
    final on = filter == selected;
    final style = on ? AppType.label : AppType.bodySmall;
    return SizedBox(
      height: 48,
      child: TapSurface(
        decoration: BoxDecoration(
          color: on ? tone.selectedFill : tone.idleFill,
          borderRadius: AppRadius.r12,
        ),
        selected: on,
        onPressed: () => onSelected(filter),
        child: Center(
          child: Text(
            _labels[filter]!,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: style.copyWith(
              color: on ? tone.selectedText : tone.idleText,
            ),
          ),
        ),
      ),
    );
  }
}
