import 'package:flutter/material.dart';

import '../theme/tokens.dart';
import '../widgets/tap_surface.dart';
import 'large_text.dart';

const _height = 56.0;

/// A primary button with a trailing arrow, which the shared PrimaryButton cannot show.
class ArrowButton extends StatelessWidget {
  const ArrowButton({super.key, required this.label, required this.onPressed});

  final String label;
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
    return Opacity(
      opacity: onPressed == null ? 0.64 : 1,
      child: TapSurface(
        decoration: _fill,
        onPressed: onPressed,
        child: DecoratedBox(
          position: DecorationPosition.foreground,
          decoration: _highlight,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: _height),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: AppSpace.s16),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                spacing: AppSpace.s8,
                children: [
                  Flexible(
                    child: Text(
                      label,
                      maxLines: isLargeText(context) ? 2 : 1,
                      textAlign: TextAlign.center,
                      overflow: TextOverflow.ellipsis,
                      style: AppType.title.copyWith(color: AppColors.onDark),
                    ),
                  ),
                  const Icon(
                    Icons.arrow_forward,
                    size: 24,
                    color: AppColors.onDark,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
