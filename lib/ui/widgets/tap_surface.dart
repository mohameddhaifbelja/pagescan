import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';

/// A decorated tap area with a clipped ripple and button semantics.
class TapSurface extends StatelessWidget {
  const TapSurface({
    super.key,
    required this.decoration,
    required this.onPressed,
    required this.child,
    this.semanticLabel,
    this.selected,
    this.onLongPress,
    this.onDoubleTap,
    this.excludeSemantics = false,
  });

  final BoxDecoration decoration;
  final VoidCallback? onPressed;
  final Widget child;
  final String? semanticLabel;
  final bool? selected;
  final VoidCallback? onLongPress;

  /// When set, a single tap waits [kDoubleTapTimeout] to tell it from a double tap.
  final VoidCallback? onDoubleTap;
  final bool excludeSemantics;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      container: true,
      button: true,
      enabled: onPressed != null,
      selected: selected,
      label: semanticLabel,
      excludeSemantics: excludeSemantics,
      onTap: excludeSemantics ? onPressed : null,
      onLongPress: excludeSemantics ? onLongPress : null,
      customSemanticsActions: onDoubleTap == null
          ? null
          : {const CustomSemanticsAction(label: 'Zoom'): onDoubleTap!},
      child: DecoratedBox(
        decoration: decoration,
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            onTap: onPressed,
            onLongPress: onLongPress,
            onDoubleTap: onDoubleTap,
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
