import 'package:flutter/material.dart';

/// A decorated tap area with a clipped ripple and button semantics.
class TapSurface extends StatelessWidget {
  const TapSurface({
    super.key,
    required this.decoration,
    required this.onPressed,
    required this.child,
    this.semanticLabel,
    this.selected,
  });

  final BoxDecoration decoration;
  final VoidCallback? onPressed;
  final Widget child;
  final String? semanticLabel;
  final bool? selected;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      container: true,
      button: true,
      enabled: onPressed != null,
      selected: selected,
      label: semanticLabel,
      child: DecoratedBox(
        decoration: decoration,
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            onTap: onPressed,
            customBorder: decoration.shape == BoxShape.circle
                ? const CircleBorder()
                : null,
            borderRadius: decoration.borderRadius?.resolve(
              Directionality.of(context),
            ),
            child: child,
          ),
        ),
      ),
    );
  }
}
