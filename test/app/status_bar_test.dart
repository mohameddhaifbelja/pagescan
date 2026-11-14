import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pagescan/ui/camera/camera_screen.dart';
import 'package:pagescan/ui/library/library_screen.dart';
import 'package:pagescan/ui/theme/tokens.dart';
import 'package:pagescan/ui/workspace/workspace_screen.dart';

import 'app_harness.dart';

void main() {
  late Directory dir;
  late AppHarness h;

  setUp(() {
    dir = Directory.systemTemp.createTempSync('status_bar');
    h = AppHarness(dir);
  });
  tearDown(() => dir.deleteSync(recursive: true));

  Brightness? icons() => SystemChrome.latestStyle?.statusBarIconBrightness;

  Brightness? navIcons() =>
      SystemChrome.latestStyle?.systemNavigationBarIconBrightness;

  Color? navBar() => SystemChrome.latestStyle?.systemNavigationBarColor;

  testWidgets('status bar icons are light on dark screens, dark on light', (
    tester,
  ) async {
    await h.pump(tester);
    expect(find.byType(LibraryScreen), findsOneWidget);
    expect(icons(), Brightness.dark);
    expect(navIcons(), Brightness.dark);
    expect(navBar(), AppColors.ground);

    await h.nextShot(tester, 'shot');
    await h.tapText(tester, 'Scan a page');
    expect(find.byType(CameraScreen), findsOneWidget);
    expect(icons(), Brightness.light);
    expect(navIcons(), Brightness.light);
    expect(navBar(), AppColors.darkGround);

    await h.shoot(tester);
    expect(find.text('Adjust page 1'), findsOneWidget);
    expect(icons(), Brightness.light);
    expect(navBar(), AppColors.darkGround);

    await h.tapText(tester, 'Flatten page');
    expect(find.byType(WorkspaceScreen), findsOneWidget);
    expect(icons(), Brightness.dark);

    await h.back(tester);
    expect(find.byType(LibraryScreen), findsOneWidget);
    expect(icons(), Brightness.dark);
    expect(navBar(), AppColors.ground);
  });
}
