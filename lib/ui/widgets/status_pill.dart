import 'package:flutter/material.dart';

import '../theme/tokens.dart';

/// A small accent label for a document state such as Draft.
class StatusPill extends StatelessWidget {
  const StatusPill({super.key, required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 32,
      child: DecoratedBox(
        decoration: const BoxDecoration(
          color: AppColors.accentTint,
          borderRadius: AppRadius.r16,
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: AppSpace.s12),
          child: Center(
            widthFactor: 1,
            child: Text(
              label,
              style: AppType.captionStrong.copyWith(color: AppColors.accent),
            ),
          ),
        ),
      ),
    );
  }
}
