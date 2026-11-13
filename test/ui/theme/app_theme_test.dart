import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pagescan/ui/theme/app_theme.dart';
import 'package:pagescan/ui/theme/tokens.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('the font is bundled with weights 500 and 700', () async {
    final manifest =
        jsonDecode(await rootBundle.loadString('FontManifest.json'))
            as List<Object?>;
    final family = manifest.cast<Map<String, Object?>>().singleWhere(
      (f) => f['family'] == AppType.fontFamily,
    );
    final fonts = (family['fonts']! as List<Object?>)
        .cast<Map<String, Object?>>();

    expect(fonts.map((f) => f['weight']), unorderedEquals([500, 700]));
    for (final font in fonts) {
      final bytes = await rootBundle.load(font['asset']! as String);
      expect(bytes.lengthInBytes, greaterThan(0));
    }
  });

  test('the font licence ships with the app', () async {
    final licence = await rootBundle.loadString('assets/fonts/OFL.txt');

    expect(licence, contains('SIL OPEN FONT LICENSE'));
  });

  test('the text styles use four sizes and two weights only', () {
    final styles = [
      for (final theme in [AppTheme.light, AppTheme.dark]) ...[
        theme.textTheme.headlineMedium!,
        theme.textTheme.titleMedium!,
        theme.textTheme.bodyLarge!,
        theme.textTheme.bodyMedium!,
        theme.textTheme.labelLarge!,
        theme.textTheme.labelMedium!,
        theme.textTheme.labelSmall!,
      ],
    ];

    expect(styles.map((s) => s.fontSize).toSet(), {12.0, 14.0, 16.0, 28.0});
    expect(styles.map((s) => s.fontWeight).toSet(), {
      FontWeight.w500,
      FontWeight.w700,
    });
    expect(styles.map((s) => s.fontFamily).toSet(), {AppType.fontFamily});
    expect(AppType.display.letterSpacing, -0.5);
  });

  test('the light theme sits on the ground with ink text', () {
    final theme = AppTheme.light;

    expect(theme.brightness, Brightness.light);
    expect(theme.scaffoldBackgroundColor, const Color(0xFFF4F5F7));
    expect(theme.colorScheme.primary, const Color(0xFF2459E0));
    expect(theme.colorScheme.error, const Color(0xFFB3261E));
    expect(theme.textTheme.bodyLarge!.color, const Color(0xFF101319));
  });

  test('the dark theme sits on the dark ground with white text', () {
    final theme = AppTheme.dark;

    expect(theme.brightness, Brightness.dark);
    expect(theme.scaffoldBackgroundColor, const Color(0xFF0C0E12));
    expect(theme.colorScheme.primary, const Color(0xFF2459E0));
    expect(theme.textTheme.bodyLarge!.color, const Color(0xFFFFFFFF));
  });

  test('the tokens carry the mockup values', () {
    expect(AppColors.inkBody, const Color(0xCC101319));
    expect(AppColors.inkMuted, const Color(0xA3101319));
    expect(AppColors.accentTint, const Color(0x0F2459E0));
    expect(AppColors.onDarkSurface, const Color(0x14FFFFFF));
    expect(AppColors.onDarkMuted, const Color(0xB8FFFFFF));
    expect(AppColors.outline, const Color(0xFF7AA2FF));
    expect(AppShadows.card.single.blurRadius, 16);
    expect(AppShadows.raised.single.offset, const Offset(0, 16));
    expect(AppShadows.glow.single.color, const Color(0x522459E0));
  });
}
