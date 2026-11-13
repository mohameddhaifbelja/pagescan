import 'package:flutter/material.dart';

import '../theme/tokens.dart';
import 'tap_surface.dart';

/// A 48 square icon button for headers and toolbars, light or on dark.
class SquareIconButton extends StatelessWidget {
  const SquareIconButton({
    super.key,
    required this.icon,
    required this.semanticLabel,
    required this.onPressed,
    this.tone = AppTone.light,
  });

  final IconData icon;
  final String semanticLabel;
  final VoidCallback? onPressed;
  final AppTone tone;

  @override
  Widget build(BuildContext context) {
    return SizedBox.square(
      dimension: 48,
      child: TapSurface(
        decoration: BoxDecoration(
          color: tone.idleFill,
          borderRadius: AppRadius.r16,
        ),
        semanticLabel: semanticLabel,
        onPressed: onPressed,
        child: Center(child: Icon(icon, size: 24, color: tone.icon)),
      ),
    );
  }
}
