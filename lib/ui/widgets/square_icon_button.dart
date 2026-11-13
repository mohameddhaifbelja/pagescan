import 'package:flutter/material.dart';

import '../theme/tokens.dart';
import 'tap_surface.dart';

/// A square icon button, 48 by default, for headers and toolbars, light or on dark.
class SquareIconButton extends StatelessWidget {
  const SquareIconButton({
    super.key,
    required this.icon,
    required this.semanticLabel,
    required this.onPressed,
    this.tone = AppTone.light,
    this.dimension = 48,
  }) : assert(dimension >= 48);

  final IconData icon;
  final String semanticLabel;
  final VoidCallback? onPressed;
  final AppTone tone;
  final double dimension;

  @override
  Widget build(BuildContext context) {
    return Opacity(
      opacity: onPressed == null ? 0.64 : 1,
      child: SizedBox.square(
        dimension: dimension,
        child: TapSurface(
          decoration: BoxDecoration(
            color: tone.idleFill,
            borderRadius: AppRadius.r16,
          ),
          semanticLabel: semanticLabel,
          onPressed: onPressed,
          child: Center(child: Icon(icon, size: 24, color: tone.icon)),
        ),
      ),
    );
  }
}
