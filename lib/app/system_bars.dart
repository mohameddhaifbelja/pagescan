import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

/// Light status and navigation bar icons, for the dark camera and editor.
const onDarkScreen = SystemUiOverlayStyle(
  statusBarIconBrightness: Brightness.light,
  statusBarBrightness: Brightness.dark,
  systemNavigationBarIconBrightness: Brightness.light,
);

/// Dark status and navigation bar icons, for every light screen.
const onLightScreen = SystemUiOverlayStyle(
  statusBarIconBrightness: Brightness.dark,
  statusBarBrightness: Brightness.light,
  systemNavigationBarIconBrightness: Brightness.dark,
);

/// [child] with bar icons set by [style]; the innermost such region on screen wins.
Widget withBars(SystemUiOverlayStyle style, Widget child) =>
    AnnotatedRegion<SystemUiOverlayStyle>(value: style, child: child);
