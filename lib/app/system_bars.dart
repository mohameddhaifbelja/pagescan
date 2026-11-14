import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../ui/theme/tokens.dart';

/// Light bar icons on a dark navigation bar, for the camera and editor.
const onDarkScreen = SystemUiOverlayStyle(
  statusBarIconBrightness: Brightness.light,
  systemNavigationBarColor: AppColors.darkGround,
  systemNavigationBarIconBrightness: Brightness.light,
);

/// Dark bar icons on a light navigation bar, for every light screen.
const onLightScreen = SystemUiOverlayStyle(
  statusBarIconBrightness: Brightness.dark,
  systemNavigationBarColor: AppColors.ground,
  systemNavigationBarIconBrightness: Brightness.dark,
);

/// [child] with bar icons set by [style]; the innermost such region on screen wins.
Widget withBars(SystemUiOverlayStyle style, Widget child) =>
    AnnotatedRegion<SystemUiOverlayStyle>(value: style, child: child);
