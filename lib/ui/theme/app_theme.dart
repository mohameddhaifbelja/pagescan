import 'package:flutter/material.dart';

import 'tokens.dart';

/// The light theme for most screens and the dark one for camera and editor.
abstract final class AppTheme {
  static final light = _build(
    brightness: Brightness.light,
    ground: AppColors.ground,
    surface: AppColors.surface,
    text: AppColors.ink,
    body: AppColors.inkBody,
    defaultText: AppColors.ink,
    muted: AppColors.inkMuted,
  );

  static final dark = _build(
    brightness: Brightness.dark,
    ground: AppColors.darkGround,
    surface: AppColors.darkGround,
    text: AppColors.onDark,
    body: AppColors.onDarkBody,
    defaultText: AppColors.onDarkBody,
    muted: AppColors.onDarkMuted,
  );

  static ThemeData _build({
    required Brightness brightness,
    required Color ground,
    required Color surface,
    required Color text,
    required Color body,
    required Color defaultText,
    required Color muted,
  }) {
    final display = AppType.display.copyWith(color: text);
    final title = AppType.title.copyWith(color: text);
    final caption = AppType.caption.copyWith(color: muted);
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
        displayLarge: display,
        displayMedium: display,
        displaySmall: display,
        headlineLarge: display,
        headlineMedium: display,
        headlineSmall: display,
        titleLarge: title,
        titleMedium: title,
        titleSmall: AppType.label.copyWith(color: text),
        bodyLarge: AppType.body.copyWith(color: body),
        bodyMedium: AppType.bodySmall.copyWith(color: defaultText),
        bodySmall: caption,
        labelLarge: AppType.label.copyWith(color: text),
        labelMedium: AppType.captionStrong.copyWith(color: text),
        labelSmall: caption,
      ),
    );
  }
}
