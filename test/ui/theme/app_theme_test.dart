import 'dart:convert';

import 'package:flutter/material.dart';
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

  test('every text style uses four sizes and two weights only', () {
    final styles = [
      for (final theme in [AppTheme.light, AppTheme.dark]) ..._slots(theme),
    ];

    expect(styles, hasLength(30));
    expect(styles.map((s) => s.fontSize).toSet(), {12.0, 14.0, 16.0, 28.0});
    expect(styles.map((s) => s.fontWeight).toSet(), {
      FontWeight.w500,
      FontWeight.w700,
    });
    expect(styles.map((s) => s.fontFamily).toSet(), {AppType.fontFamily});
    expect(AppType.display.letterSpacing, -0.5);
  });

  test('body text is 80%, light default text is ink, captions are 64%', () {
    for (final (theme, body, text, muted) in [
      (AppTheme.light, AppColors.inkBody, AppColors.ink, AppColors.inkMuted),
      (
        AppTheme.dark,
        AppColors.onDarkBody,
        AppColors.onDarkBody,
        AppColors.onDarkMuted,
      ),
    ]) {
      expect(theme.textTheme.bodyLarge!.color, body);
      expect(theme.textTheme.bodyMedium!.color, text);
      expect(theme.textTheme.bodySmall!.color, muted);
      expect(theme.textTheme.labelSmall!.color, muted);
    }
  });

  test('the light theme sits on the ground with ink text', () {
    final theme = AppTheme.light;

    expect(theme.brightness, Brightness.light);
    expect(theme.scaffoldBackgroundColor, const Color(0xFFF4F5F7));
    expect(theme.colorScheme.primary, const Color(0xFF2459E0));
    expect(theme.colorScheme.error, const Color(0xFFB3261E));
    expect(theme.textTheme.titleMedium!.color, const Color(0xFF101319));
  });

  test('the dark theme sits on the dark ground with white text', () {
    final theme = AppTheme.dark;

    expect(theme.brightness, Brightness.dark);
    expect(theme.scaffoldBackgroundColor, const Color(0xFF0C0E12));
    expect(theme.colorScheme.primary, const Color(0xFF2459E0));
    expect(theme.textTheme.titleMedium!.color, const Color(0xFFFFFFFF));
  });
}

List<TextStyle> _slots(ThemeData theme) {
  final t = theme.textTheme;
  return [
    t.displayLarge!,
    t.displayMedium!,
    t.displaySmall!,
    t.headlineLarge!,
    t.headlineMedium!,
    t.headlineSmall!,
    t.titleLarge!,
    t.titleMedium!,
    t.titleSmall!,
    t.bodyLarge!,
    t.bodyMedium!,
    t.bodySmall!,
    t.labelLarge!,
    t.labelMedium!,
    t.labelSmall!,
  ];
}
