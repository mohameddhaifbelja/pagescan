import 'package:flutter/material.dart';

import 'tokens.dart';

/// The light theme for most screens and the dark one for camera and editor.
abstract final class AppTheme {
  static final light = _build(
    brightness: Brightness.light,
    ground: AppColors.ground,
    surface: AppColors.surface,
    text: AppColors.ink,
  );

  static final dark = _build(
    brightness: Brightness.dark,
    ground: AppColors.darkGround,
    surface: AppColors.darkGround,
    text: AppColors.onDark,
  );

  static ThemeData _build({
    required Brightness brightness,
    required Color ground,
    required Color surface,
    required Color text,
  }) {
    return ThemeData(
      brightness: brightness,
      fontFamily: AppType.fontFamily,
      scaffoldBackgroundColor: ground,
      colorScheme: ColorScheme(
        brightness: brightness,
        primary: AppColors.accent,
        onPrimary: AppColors.onDark,
        secondary: AppColors.accent,
        onSecondary: AppColors.onDark,
        error: AppColors.danger,
        onError: AppColors.onDark,
        surface: surface,
        onSurface: text,
      ),
      textTheme: TextTheme(
        headlineMedium: AppType.display.copyWith(color: text),
        titleMedium: AppType.title.copyWith(color: text),
        bodyLarge: AppType.body.copyWith(color: text),
        bodyMedium: AppType.bodySmall.copyWith(color: text),
        labelLarge: AppType.label.copyWith(color: text),
        labelMedium: AppType.captionStrong.copyWith(color: text),
        labelSmall: AppType.caption.copyWith(color: text),
      ),
    );
  }
}
