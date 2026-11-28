import 'package:flutter/material.dart';

import '../theme/tokens.dart';
import 'tap_surface.dart';

const _height = 56.0;

/// The main call to action: accent fill, glow and a white top highlight.
class PrimaryButton extends StatelessWidget {
  const PrimaryButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.trailingIcon,
  });

  final String label;
  final IconData? icon;

  /// Shown after the label, such as an arrow to the next step.
  final IconData? trailingIcon;
  final VoidCallback? onPressed;

  static const _fill = BoxDecoration(
    color: AppColors.accent,
    borderRadius: AppRadius.r16,
    boxShadow: AppShadows.glow,
  );

  static const _highlight = BoxDecoration(
    borderRadius: AppRadius.r16,
    gradient: LinearGradient(
      begin: Alignment.topCenter,
      end: Alignment.bottomCenter,
      colors: [AppColors.highlight, AppColors.highlight, Color(0x00FFFFFF)],
      stops: [0, 1 / _height, 1 / _height],
    ),
  );

  @override
  Widget build(BuildContext context) {
    return _LabelButton(
      label: label,
      icon: icon,
      trailingIcon: trailingIcon,
      onPressed: onPressed,
      decoration: _fill,
      foreground: AppColors.onDark,
      overlay: _highlight,
    );
  }
}

/// The secondary action: accent text on the accent tint.
class TintButton extends StatelessWidget {
  const TintButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
  });

  final String label;
  final IconData? icon;
  final VoidCallback? onPressed;

  static final _fill = BoxDecoration(
    color: AppColors.accentTint,
    borderRadius: AppRadius.r16,
    border: Border.all(color: AppColors.accentTintBorder),
  );

  @override
  Widget build(BuildContext context) {
    return _LabelButton(
      label: label,
      icon: icon,
      onPressed: onPressed,
      decoration: _fill,
      foreground: AppColors.accent,
      side: AppSpace.s24,
    );
  }
}

class _LabelButton extends StatelessWidget {
  const _LabelButton({
    required this.label,
    required this.icon,
    required this.onPressed,
    required this.decoration,
    required this.foreground,
    this.trailingIcon,
    this.overlay,
    this.side = AppSpace.s16,
  });

  final String label;
  final IconData? icon;
  final IconData? trailingIcon;
  final VoidCallback? onPressed;
  final BoxDecoration decoration;
  final Color foreground;
  final BoxDecoration? overlay;
  final double side;

  @override
  Widget build(BuildContext context) {
    final content = ConstrainedBox(
      constraints: const BoxConstraints(minHeight: _height),
      child: Padding(
        padding: EdgeInsets.symmetric(horizontal: side, vertical: AppSpace.s8),
        child: Align(
          widthFactor: 1,
          heightFactor: 1,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            spacing: AppSpace.s8,
            children: [
              if (icon != null) Icon(icon, size: 24, color: foreground),
              Flexible(
                child: Text(
                  label,
                  maxLines: 2,
                  textAlign: TextAlign.center,
                  overflow: TextOverflow.ellipsis,
                  style: AppType.title.copyWith(color: foreground),
                ),
              ),
              if (trailingIcon != null)
                Icon(trailingIcon, size: 24, color: foreground),
            ],
          ),
        ),
      ),
    );
    return Opacity(
      opacity: onPressed == null ? 0.64 : 1,
      child: TapSurface(
        decoration: decoration,
        onPressed: onPressed,
        child: overlay == null
            ? content
            : DecoratedBox(
                position: DecorationPosition.foreground,
                decoration: overlay!,
                child: content,
              ),
      ),
    );
  }
}
