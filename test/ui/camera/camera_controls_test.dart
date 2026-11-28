import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pagescan/ui/camera/camera_controls.dart';
import 'package:pagescan/ui/camera/scan_camera.dart';
import 'package:pagescan/ui/theme/tokens.dart';
import 'package:pagescan/ui/widgets/square_icon_button.dart';
import 'package:pagescan/ui/widgets/tap_surface.dart';

import '../app_font.dart';

Widget app(Widget child) => MaterialApp(
  home: Scaffold(body: Center(child: child)),
);

/// [child] on a phone of [size] with the system text scaled by [scale].
Future<void> pumpOnPhone(
  WidgetTester tester,
  Widget child, {
  required Size size,
  double scale = 2,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  tester.platformDispatcher.textScaleFactorTestValue = scale;
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearAllTestValues);
  await tester.pumpWidget(
    MaterialApp(
      theme: ThemeData(fontFamily: AppType.fontFamily),
      home: Scaffold(body: child),
    ),
  );
}

void main() {
  setUpAll(loadAppFont);

  testWidgets('the mode switch reports the tapped mode and marks the current', (
    tester,
  ) async {
    final picked = <CaptureMode>[];
    await tester.pumpWidget(
      app(CaptureModeSwitch(mode: CaptureMode.single, onChanged: picked.add)),
    );

    await tester.tap(find.text('Many pages'));

    expect(picked, [CaptureMode.multiple]);
    expect(
      tester.getSemantics(find.text('One page')),
      isSemantics(
        label: 'One page',
        isButton: true,
        hasSelectedState: true,
        isSelected: true,
        hasTapAction: true,
      ),
    );
  });

  testWidgets('each mode keeps a 48 high tap target', (tester) async {
    await tester.pumpWidget(
      app(CaptureModeSwitch(mode: CaptureMode.single, onChanged: (_) {})),
    );

    expect(tester.getSize(find.byType(TapSurface).first).height, 48);
  });

  testWidgets(
    'the mode switch shrinks between two buttons at 320 wide, text x2',
    (tester) async {
      await pumpOnPhone(
        tester,
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            SquareIconButton(
              icon: Icons.close,
              semanticLabel: 'a',
              onPressed: () {},
            ),
            Flexible(
              child: CaptureModeSwitch(
                mode: CaptureMode.single,
                onChanged: (_) {},
              ),
            ),
            SquareIconButton(
              icon: Icons.flash_off,
              semanticLabel: 'b',
              onPressed: () {},
            ),
          ],
        ),
        size: const Size(320, 640),
      );

      expect(tester.takeException(), isNull);
      expect(
        tester.getRect(find.bySemanticsLabel('b')).right,
        lessThanOrEqualTo(320),
      );
      for (final segment in tester.widgetList(find.byType(TapSurface))) {
        expect(tester.getRect(find.byWidget(segment)).height, 48);
      }
    },
  );

  for (final width in [320.0, 360.0]) {
    for (final scale in [1.3, 2.0]) {
      testWidgets(
        'mode labels are shrunk, not cut, at $width wide, text x$scale',
        (tester) async {
          await pumpOnPhone(
            tester,
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                SquareIconButton(
                  icon: Icons.close,
                  semanticLabel: 'a',
                  onPressed: () {},
                ),
                Flexible(
                  child: CaptureModeSwitch(
                    mode: CaptureMode.single,
                    onChanged: (_) {},
                  ),
                ),
                SquareIconButton(
                  icon: Icons.flash_off,
                  semanticLabel: 'b',
                  onPressed: () {},
                ),
              ],
            ),
            size: Size(width, 640),
            scale: scale,
          );

          for (final mode in CaptureMode.values) {
            final label = tester.renderObject<RenderParagraph>(
              find.text(mode.label),
            );
            expect(label.didExceedMaxLines, isFalse);
            expect(
              label.size.height,
              greaterThanOrEqualTo(
                label.getMinIntrinsicHeight(label.size.width),
              ),
            );
          }
        },
      );
    }
  }

  testWidgets('the mode segment ripple is rounded', (tester) async {
    await tester.pumpWidget(
      app(CaptureModeSwitch(mode: CaptureMode.single, onChanged: (_) {})),
    );

    final ink = tester.widget<InkWell>(find.byType(InkWell).first);
    expect(ink.borderRadius, AppRadius.r16);
  });

  testWidgets('the shutter ripple is round', (tester) async {
    await tester.pumpWidget(app(ShutterButton(onPressed: () {})));

    final ink = tester.widget<InkWell>(
      find.descendant(
        of: find.byType(ShutterButton),
        matching: find.byType(InkWell),
      ),
    );
    expect(ink.customBorder, isA<CircleBorder>());
  });

  testWidgets('the shutter reports taps only while enabled', (tester) async {
    var shots = 0;
    await tester.pumpWidget(app(ShutterButton(onPressed: () => shots++)));
    await tester.tap(find.bySemanticsLabel('Take photo'));
    await tester.pumpWidget(app(const ShutterButton(onPressed: null)));
    await tester.tap(find.bySemanticsLabel('Take photo'));

    expect(shots, 1);
    expect(tester.getSize(find.byType(ShutterButton)), const Size(80, 80));
  });

  testWidgets('a busy shutter spins at full strength and ignores taps', (
    tester,
  ) async {
    var shots = 0;
    await tester.pumpWidget(
      app(ShutterButton(onPressed: () => shots++, busy: true)),
    );
    await tester.tap(find.bySemanticsLabel('Taking photo'));

    expect(shots, 0);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(tester.widget<Opacity>(find.byType(Opacity)).opacity, 1);
  });

  testWidgets('a busy shutter the screen has disabled is not dimmed', (
    tester,
  ) async {
    await tester.pumpWidget(
      app(const ShutterButton(onPressed: null, busy: true)),
    );

    expect(tester.widget<Opacity>(find.byType(Opacity)).opacity, 1);
  });

  testWidgets('Done shows the page count and is off with no pages', (
    tester,
  ) async {
    var done = 0;
    await tester.pumpWidget(
      app(DoneButton(pageCount: 0, onPressed: () => done++)),
    );
    await tester.tap(find.bySemanticsLabel('Done, 0 pages scanned'));
    expect(find.text('0'), findsNothing);

    await tester.pumpWidget(
      app(DoneButton(pageCount: 3, onPressed: () => done++)),
    );
    await tester.tap(find.bySemanticsLabel('Done, 3 pages scanned'));

    expect(find.text('3'), findsOneWidget);
    expect(done, 1);

    await tester.pumpWidget(
      app(const DoneButton(pageCount: 3, onPressed: null)),
    );
    await tester.tap(find.bySemanticsLabel('Done, 3 pages scanned'));
    expect(done, 1);

    await tester.pumpWidget(app(DoneButton(pageCount: 1, onPressed: () {})));
    expect(find.bySemanticsLabel('Done, 1 page scanned'), findsOneWidget);
  });

  testWidgets('the finder status says whether a page is held in view', (
    tester,
  ) async {
    await tester.pumpWidget(app(const FinderStatus(pageFound: false)));
    expect(find.text('Looking for a page'), findsOneWidget);

    await tester.pumpWidget(app(const FinderStatus(pageFound: true)));
    expect(find.text('Page found. Hold steady'), findsOneWidget);
    expect(
      tester.getSemantics(find.text('Page found. Hold steady')),
      matchesSemantics(label: 'Page found. Hold steady', isLiveRegion: true),
    );
  });

  testWidgets('the finder status shrinks to fit 320 wide, text x2', (
    tester,
  ) async {
    await pumpOnPhone(
      tester,
      const Center(child: FinderStatus(pageFound: true)),
      size: const Size(320, 640),
    );

    expect(tester.takeException(), isNull);
  });

  testWidgets('a denied permission offers retry and import', (tester) async {
    final taps = <String>[];
    await tester.pumpWidget(
      app(
        CameraFailureView(
          failure: CameraFailure.permissionDenied,
          onRetry: () => taps.add('retry'),
          onImport: () => taps.add('import'),
        ),
      ),
    );

    expect(find.textContaining('Camera access is off'), findsOneWidget);
    await tester.tap(find.text('Retry'));
    await tester.tap(find.text('Import a photo instead'));
    expect(taps, ['retry', 'import']);
  });

  testWidgets('a missing camera offers import but no retry', (tester) async {
    await tester.pumpWidget(
      app(
        CameraFailureView(
          failure: CameraFailure.noCamera,
          onRetry: () {},
          onImport: () {},
        ),
      ),
    );

    expect(find.text('No camera found on this device.'), findsOneWidget);
    expect(find.text('Retry'), findsNothing);
    expect(find.text('Import a photo instead'), findsOneWidget);
  });

  for (final size in [const Size(288, 420), const Size(320, 480)]) {
    testWidgets(
      'the failure view scrolls instead of overflowing at $size, text x2',
      (tester) async {
        await pumpOnPhone(
          tester,
          CameraFailureView(
            failure: CameraFailure.permissionDenied,
            onRetry: () {},
            onImport: () {},
          ),
          size: size,
        );

        expect(tester.takeException(), isNull);
        await tester.scrollUntilVisible(
          find.text('Import a photo instead'),
          100,
        );
        expect(
          find.text('Import a photo instead').hitTestable(),
          findsOneWidget,
        );
      },
    );
  }

  testWidgets('the import link is laid out in full at 320 wide, text x2', (
    tester,
  ) async {
    await pumpOnPhone(
      tester,
      CameraFailureView(
        failure: CameraFailure.noCamera,
        onRetry: () {},
        onImport: () {},
      ),
      size: const Size(320, 640),
    );

    final label = tester.renderObject<RenderParagraph>(
      find.text('Import a photo instead'),
    );
    expect(label.size.height, label.getMinIntrinsicHeight(label.size.width));
    expect(label.size.height, greaterThan(48));
  });
}
