import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pagescan/ui/theme/app_theme.dart';

/// Wraps [child] in an app using the v2 light theme.
Widget host(Widget child) {
  return MaterialApp(
    theme: AppTheme.light,
    home: Scaffold(body: Center(child: child)),
  );
}

/// The first decoration found among [widget]'s descendants.
BoxDecoration decorationOf(WidgetTester tester, Finder widget) {
  final box = tester.widget<DecoratedBox>(
    find.descendant(of: widget, matching: find.byType(DecoratedBox)).first,
  );
  return box.decoration as BoxDecoration;
}
