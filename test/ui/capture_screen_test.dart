import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pagescan/ui/capture_camera.dart';
import 'package:pagescan/ui/capture_screen.dart';

class FakeCamera implements CaptureCamera {
  FakeCamera({this.failure});

  CameraFailure? failure;
  int opens = 0;
  int closes = 0;

  @override
  Future<void> open() async {
    opens++;
    final f = failure;
    if (f != null) throw CameraError(f);
  }

  @override
  Widget buildPreview() => const ColoredBox(
    key: Key('fake-preview'),
    color: Colors.grey,
    child: SizedBox.expand(),
  );

  @override
  Future<String> takePicture() async => '/tmp/shot.jpg';

  @override
  Future<void> close() async => closes++;
}

Future<List<String>> pumpCapture(WidgetTester tester, FakeCamera camera) async {
  final captured = <String>[];
  await tester.pumpWidget(
    MaterialApp(
      home: CaptureScreen(camera: camera, onCaptured: captured.add),
    ),
  );
  await tester.pump();
  return captured;
}

void main() {
  testWidgets('shows the preview and reports the shot on shutter', (
    tester,
  ) async {
    final captured = await pumpCapture(tester, FakeCamera());

    expect(find.byKey(const Key('fake-preview')), findsOneWidget);
    await tester.tap(find.byTooltip('Take picture'));
    await tester.pump();

    expect(captured, ['/tmp/shot.jpg']);
  });

  testWidgets('explains a missing camera instead of crashing', (tester) async {
    await pumpCapture(tester, FakeCamera(failure: CameraFailure.noCamera));

    expect(find.text('No camera found on this device.'), findsOneWidget);
    expect(find.byTooltip('Take picture'), findsNothing);
  });

  testWidgets('denied permission shows a message and retry reopens', (
    tester,
  ) async {
    final camera = FakeCamera(failure: CameraFailure.permissionDenied);
    await pumpCapture(tester, camera);

    expect(find.textContaining('Camera access is off'), findsOneWidget);

    camera.failure = null;
    await tester.tap(find.text('Retry'));
    await tester.pump();

    expect(camera.opens, 2);
    expect(find.byKey(const Key('fake-preview')), findsOneWidget);
  });

  testWidgets('closes the camera when paused and reopens on resume', (
    tester,
  ) async {
    final camera = FakeCamera();
    await pumpCapture(tester, camera);

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    await tester.pump();
    expect(camera.closes, 1);

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();
    expect(camera.opens, 2);
    expect(find.byKey(const Key('fake-preview')), findsOneWidget);
  });

  testWidgets('closes the camera when the screen goes away', (tester) async {
    final camera = FakeCamera();
    await pumpCapture(tester, camera);

    await tester.pumpWidget(const SizedBox());

    expect(camera.closes, 1);
  });
}
