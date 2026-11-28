import 'package:flutter/material.dart';

import '../theme/tokens.dart';

/// A white card framing a page image, ringed in accent when selected.
class PaperThumbnail extends StatelessWidget {
  const PaperThumbnail({super.key, required this.child, this.selected = false});

  final Widget child;
  final bool selected;

  static const _ring = BoxShadow(color: AppColors.accent, spreadRadius: 4);

  @override
  Widget build(BuildContext context) {
    return Semantics(
      container: true,
      selected: selected,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: AppRadius.r16,
          boxShadow: selected
              ? const [...AppShadows.raised, _ring]
              : AppShadows.card,
        ),
        child: Padding(
          padding: const EdgeInsets.all(AppSpace.s8),
          child: child,
        ),
      ),
    );
  }
}
