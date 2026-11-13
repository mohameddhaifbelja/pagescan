import 'package:flutter/services.dart';
import 'package:pagescan/ui/theme/tokens.dart';

/// Loads the bundled Plus Jakarta Sans so text measures as on a device.
Future<void> loadAppFont() async {
  await (FontLoader(AppType.fontFamily)
        ..addFont(rootBundle.load('assets/fonts/PlusJakartaSans-Medium.ttf'))
        ..addFont(rootBundle.load('assets/fonts/PlusJakartaSans-Bold.ttf')))
      .load();
}
