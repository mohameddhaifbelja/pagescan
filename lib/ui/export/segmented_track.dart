import 'package:flutter/material.dart';

import '../theme/tokens.dart';
import '../widgets/tap_surface.dart';

/// Equal segments on a grey track picking exactly one option; a null [onSelected] disables it.
class SegmentedTrack<T> extends StatelessWidget {
  const SegmentedTrack({
    super.key,
    required this.options,
    required this.selected,
    required this.labelOf,
    required this.onSelected,
  });

  final List<T> options;
  final T selected;
  final String Function(T option) labelOf;
  final ValueChanged<T>? onSelected;

  static const _pill = BorderRadius.all(Radius.circular(AppSpace.s8));

  @override
  Widget build(BuildContext context) {
    final last = options.length - 1;
    return DecoratedBox(
      decoration: const BoxDecoration(
        color: AppColors.ground,
        borderRadius: AppRadius.r12,
      ),
      child: Row(
        children: [
          for (final (i, option) in options.indexed)
            Expanded(
              child: _segment(option, first: i == 0, last: i == last),
            ),
        ],
      ),
    );
  }

  Widget _segment(T option, {required bool first, required bool last}) {
    final on = option == selected;
    final select = onSelected;
    // The whole 48-high slot is the tap target; the visible pill sits inside it.
    return SizedBox(
      height: 48,
      child: TapSurface(
        decoration: const BoxDecoration(borderRadius: AppRadius.r12),
        selected: on,
        onPressed: select == null ? null : () => select(option),
        child: Padding(
          padding: EdgeInsets.fromLTRB(
            first ? AppSpace.s4 : 0,
            AppSpace.s4,
            last ? AppSpace.s4 : 0,
            AppSpace.s4,
          ),
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: on ? AppColors.ink : null,
              borderRadius: _pill,
            ),
            child: Center(
              child: Text(
                labelOf(option),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: (on ? AppType.label : AppType.bodySmall).copyWith(
                  color: on ? AppColors.surface : AppColors.ink,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
