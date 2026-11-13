import 'package:flutter/painting.dart';

/// Colours from the v2 mockups; alpha percentages are rounded to the nearest byte.
abstract final class AppColors {
  static const ground = Color(0xFFF4F5F7);
  static const surface = Color(0xFFFFFFFF);
  static const ink = Color(0xFF101319);
  static const inkBody = Color(0xCC101319);
  static const inkMuted = Color(0xA3101319);
  static const inkTint = Color(0x0F101319);
  static const accent = Color(0xFF2459E0);
  static const accentTint = Color(0x0F2459E0);
  static const accentTintBorder = Color(0x142459E0);
  static const danger = Color(0xFFB3261E);
  static const darkGround = Color(0xFF0C0E12);
  static const onDarkSurface = Color(0x14FFFFFF);
  static const onDark = Color(0xFFFFFFFF);
  static const onDarkBody = Color(0xCCFFFFFF);
  static const onDarkMuted = Color(0xB8FFFFFF);
  static const outline = Color(0xFF7AA2FF);
  static const highlight = Color(0x52FFFFFF);
}

/// The four sizes and two weights of the type scale, colourless.
abstract final class AppType {
  static const fontFamily = 'PlusJakartaSans';

  static const display = TextStyle(
    fontFamily: fontFamily,
    fontSize: 28,
    fontWeight: FontWeight.w700,
    letterSpacing: -0.5,
  );
  static const title = TextStyle(
    fontFamily: fontFamily,
    fontSize: 16,
    fontWeight: FontWeight.w700,
  );
  static const body = TextStyle(
    fontFamily: fontFamily,
    fontSize: 16,
    fontWeight: FontWeight.w500,
    height: 1.5,
  );
  static const bodySmall = TextStyle(
    fontFamily: fontFamily,
    fontSize: 14,
    fontWeight: FontWeight.w500,
  );
  static const label = TextStyle(
    fontFamily: fontFamily,
    fontSize: 14,
    fontWeight: FontWeight.w700,
  );
  static const caption = TextStyle(
    fontFamily: fontFamily,
    fontSize: 12,
    fontWeight: FontWeight.w500,
  );
  static const captionStrong = TextStyle(
    fontFamily: fontFamily,
    fontSize: 12,
    fontWeight: FontWeight.w700,
  );
}

/// The spacing scale; no other gaps or paddings are used.
abstract final class AppSpace {
  static const s4 = 4.0;
  static const s8 = 8.0;
  static const s12 = 12.0;
  static const s16 = 16.0;
  static const s24 = 24.0;
  static const s32 = 32.0;
}

/// Corner radii.
abstract final class AppRadius {
  static const r12 = BorderRadius.all(Radius.circular(12));
  static const r16 = BorderRadius.all(Radius.circular(16));
  static const r24 = BorderRadius.all(Radius.circular(24));
}

/// Blue-tinted soft shadows.
abstract final class AppShadows {
  static const card = [
    BoxShadow(color: Color(0x0F2459E0), offset: Offset(0, 4), blurRadius: 16),
  ];
  static const raised = [
    BoxShadow(color: Color(0x1F2459E0), offset: Offset(0, 16), blurRadius: 32),
  ];
  static const glow = [
    BoxShadow(color: Color(0x522459E0), offset: Offset(0, 12), blurRadius: 24),
  ];
}

/// Whether a control sits on the light ground or the dark camera ground.
enum AppTone {
  light(
    idleFill: AppColors.inkTint,
    idleText: AppColors.ink,
    icon: AppColors.ink,
    selectedFill: AppColors.ink,
    selectedText: AppColors.surface,
  ),
  dark(
    idleFill: AppColors.onDarkSurface,
    idleText: AppColors.onDarkBody,
    icon: AppColors.onDark,
    selectedFill: AppColors.onDark,
    selectedText: AppColors.ink,
  );

  const AppTone({
    required this.idleFill,
    required this.idleText,
    required this.icon,
    required this.selectedFill,
    required this.selectedText,
  });

  final Color idleFill;
  final Color idleText;
  final Color icon;
  final Color selectedFill;
  final Color selectedText;
}
