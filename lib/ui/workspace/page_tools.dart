import 'package:flutter/material.dart';

import '../../core/model/doc_page.dart';
import '../../core/model/scan_filter.dart';
import '../theme/tokens.dart';
import '../widgets/chip_selector.dart';
import '../widgets/tap_surface.dart';

const _filterLabels = {
  ScanFilter.original: 'Original',
  ScanFilter.enhance: 'Enhance',
  ScanFilter.grayscale: 'Gray',
  ScanFilter.blackWhite: 'B&W',
};

/// Why Corners is disabled on a page without its original photo.
const cornersUnavailable =
    'Corners can no longer be adjusted: the original photo was deleted at Finish.';

/// The filter row and tool bar acting on the selected [page].
class PageTools extends StatelessWidget {
  const PageTools({
    super.key,
    required this.page,
    required this.onFilter,
    required this.onCorners,
    required this.onRetake,
    required this.onTurnLeft,
    required this.onTurnRight,
    required this.onDelete,
  });

  final DocPage page;
  final ValueChanged<ScanFilter> onFilter;
  final VoidCallback onCorners;
  final VoidCallback onRetake;
  final VoidCallback onTurnLeft;
  final VoidCallback onTurnRight;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    return Column(
      spacing: AppSpace.s12,
      children: [
        ChipSelector<ScanFilter>(
          options: ScanFilter.values,
          selected: page.filter,
          labelOf: (f) => _filterLabels[f]!,
          onSelected: onFilter,
        ),
        DecoratedBox(
          decoration: const BoxDecoration(
            color: AppColors.surface,
            borderRadius: AppRadius.r24,
            boxShadow: AppShadows.raised,
          ),
          child: Padding(
            padding: const EdgeInsets.all(AppSpace.s8),
            child: Row(
              children: [
                _Tool(
                  icon: Icons.crop_free,
                  label: 'Corners',
                  onPressed: page.canRedoCorners ? onCorners : null,
                  unavailable: cornersUnavailable,
                ),
                _Tool(
                  icon: Icons.photo_camera_outlined,
                  label: 'Retake',
                  onPressed: onRetake,
                ),
                _Tool(
                  icon: Icons.rotate_left,
                  label: 'Turn left',
                  onPressed: onTurnLeft,
                ),
                _Tool(
                  icon: Icons.rotate_right,
                  label: 'Turn right',
                  onPressed: onTurnRight,
                ),
                _Tool(
                  icon: Icons.delete_outline,
                  label: 'Delete',
                  onPressed: onDelete,
                  color: AppColors.danger,
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _Tool extends StatelessWidget {
  const _Tool({
    required this.icon,
    required this.label,
    required this.onPressed,
    this.color = AppColors.ink,
    this.unavailable,
  });

  final IconData icon;
  final String label;
  final VoidCallback? onPressed;
  final Color color;

  /// Shown on tap while [onPressed] is null.
  final String? unavailable;

  @override
  Widget build(BuildContext context) {
    final tool = Opacity(
      opacity: onPressed == null ? 0.32 : 1,
      child: TapSurface(
        decoration: const BoxDecoration(borderRadius: AppRadius.r16),
        onPressed: onPressed,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 56),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            spacing: AppSpace.s4,
            children: [
              Icon(icon, size: 24, color: color),
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppType.caption.copyWith(color: color),
              ),
            ],
          ),
        ),
      ),
    );
    return Expanded(
      child: onPressed == null && unavailable != null
          ? Tooltip(
              message: unavailable,
              triggerMode: TooltipTriggerMode.tap,
              child: tool,
            )
          : tool,
    );
  }
}
