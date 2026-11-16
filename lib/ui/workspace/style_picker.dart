import 'package:flutter/material.dart';

import '../../core/model/scan_filter.dart';
import '../theme/tokens.dart';
import '../widgets/tap_surface.dart';

/// How far drawing every page with a newly picked style has got.
typedef StyleProgress = ({int done, int total});

/// The name the person sees for [filter].
String styleName(ScanFilter filter) => switch (filter) {
  ScanFilter.original => 'Original',
  ScanFilter.enhance => 'Enhance',
  ScanFilter.grayscale => 'Gray',
  ScanFilter.blackWhite => 'B&W',
};

/// The document's style, to tap for the style sheet, and the progress of drawing the pages with a new one.
class StyleButton extends StatelessWidget {
  const StyleButton({
    super.key,
    required this.style,
    required this.onPressed,
    this.progress,
  });

  final ScanFilter style;
  final VoidCallback onPressed;
  final StyleProgress? progress;

  @override
  Widget build(BuildContext context) {
    final progress = this.progress;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: AppSpace.s8,
      children: [
        TapSurface(
          key: const ValueKey('style'),
          decoration: const BoxDecoration(
            color: AppColors.surface,
            borderRadius: AppRadius.r12,
            boxShadow: AppShadows.card,
          ),
          onPressed: onPressed,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 48),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: AppSpace.s12),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                spacing: AppSpace.s8,
                children: [
                  const Icon(Icons.tune, size: 20, color: AppColors.ink),
                  Flexible(
                    child: Text(
                      'Style: ${styleName(style)}',
                      style: AppType.label.copyWith(color: AppColors.ink),
                    ),
                  ),
                  const Icon(Icons.expand_more, color: AppColors.ink),
                ],
              ),
            ),
          ),
        ),
        if (progress != null) ...[
          Text(
            'Applying ${styleName(style)} to '
            '${progress.total} page${progress.total == 1 ? '' : 's'}',
            style: AppType.caption.copyWith(color: AppColors.inkMuted),
          ),
          LinearProgressIndicator(value: progress.done / progress.total),
        ],
      ],
    );
  }
}

/// Offers the four styles in a sheet with [current] marked; null when dismissed.
Future<ScanFilter?> showStylePicker(BuildContext context, ScanFilter current) =>
    showModalBottomSheet<ScanFilter>(
      context: context,
      isScrollControlled: true,
      builder: (context) => SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(vertical: AppSpace.s16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  AppSpace.s24,
                  0,
                  AppSpace.s24,
                  AppSpace.s8,
                ),
                child: Text(
                  'Style for every page',
                  style: AppType.title.copyWith(color: AppColors.ink),
                ),
              ),
              for (final filter in ScanFilter.values)
                ListTile(
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: AppSpace.s24,
                  ),
                  selected: filter == current,
                  title: Text(
                    styleName(filter),
                    style: AppType.body.copyWith(color: AppColors.ink),
                  ),
                  trailing: filter == current
                      ? const Icon(Icons.check, color: AppColors.accent)
                      : null,
                  onTap: () => Navigator.pop(context, filter),
                ),
            ],
          ),
        ),
      ),
    );
