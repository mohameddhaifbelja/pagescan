import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pagescan/ui/camera/camera_controls.dart';
import 'package:pagescan/ui/camera/scan_camera.dart';

Widget app(Widget child) => MaterialApp(
  home: Scaffold(body: Center(child: child)),
);

void main() {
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
      matchesSemantics(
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

    expect(tester.getSize(find.byType(GestureDetector).first).height, 48);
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
  });

  testWidgets('the finder status says whether a page is held in view', (
    tester,
  ) async {
    await tester.pumpWidget(app(const FinderStatus(pageFound: false)));
    expect(find.text('Looking for a page'), findsOneWidget);

    await tester.pumpWidget(app(const FinderStatus(pageFound: true)));
    expect(find.text('Page found. Hold steady'), findsOneWidget);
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
}
