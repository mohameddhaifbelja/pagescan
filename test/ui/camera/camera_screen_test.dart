import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pagescan/ui/camera/camera_screen.dart';
import 'package:pagescan/ui/camera/photo_importer.dart';
import 'package:pagescan/ui/camera/scan_camera.dart';

import 'app_font.dart';

class FakeScanCamera implements ScanCamera {
  FakeScanCamera({this.failure, this.gate});

  CameraFailure? failure;
  Completer<void>? gate;
  Completer<void>? pictureGate;
  int opens = 0;
  int closes = 0;
  bool isOpen = false;

  @override
  Future<void> open() async {
    opens++;
    await gate?.future;
    final f = failure;
    if (f != null) throw CameraError(f);
    isOpen = true;
  }

  @override
  Size get previewSize => const Size(300, 400);

  @override
  Widget buildPreview() =>
      const ColoredBox(key: Key('fake-preview'), color: Colors.grey);

  @override
  Future<void> startFrames(ValueChanged<CameraFrame> onFrame) async {}

  @override
  Future<void> stopFrames() async {}

  @override
  Future<void> setFlash(FlashSetting setting) async {}

  @override
  Future<String> takePicture() async {
    await pictureGate?.future;
    return '/tmp/shot.jpg';
  }

  @override
  Future<void> close() async {
    closes++;
    isOpen = false;
  }
}

class FakeImporter implements PhotoImporter {
  String? path = '/tmp/picked.jpg';
  Completer<void>? gate;
  int picks = 0;

  @override
  Future<String?> pickPhoto() async {
    picks++;
    await gate?.future;
    return path;
  }
}

class Harness {
  final camera = FakeScanCamera();
  final importer = FakeImporter();
  final captured = <String>[];
  final imported = <String>[];
  var done = 0;

  Future<void> pump(
    WidgetTester tester, {
    FakeScanCamera? camera,
    int initialPageCount = 0,
  }) async {
    await tester.pumpWidget(
      MaterialApp(
        home: CameraScreen(
          camera: camera ?? this.camera,
          importer: importer,
          initialPageCount: initialPageCount,
          onCaptured: captured.add,
          onImported: imported.add,
          onDone: () => done++,
          onClose: () {},
        ),
      ),
    );
    await tester.pump();
  }
}

Finder button(String label) => find.bySemanticsLabel(label);

void main() {
  setUpAll(loadAppFont);

  testWidgets('one page mode reports the shot and ends the session', (
    tester,
  ) async {
    final h = Harness();
    await h.pump(tester);

    await tester.tap(button('Take photo'));
    await tester.pump();

    expect(h.captured, ['/tmp/shot.jpg']);
    expect(h.done, 1);
  });

  testWidgets('many pages mode counts each shot and Done ends the session', (
    tester,
  ) async {
    final h = Harness();
    await h.pump(tester, initialPageCount: 3);
    expect(find.text('3'), findsOneWidget);

    await tester.tap(find.text('Many pages'));
    await tester.pump();
    await tester.tap(button('Take photo'));
    await tester.pump();
    await tester.tap(button('Take photo'));
    await tester.pump();

    expect(h.captured, hasLength(2));
    expect(h.done, 0);
    expect(find.text('5'), findsOneWidget);
    await tester.tap(button('Done, 5 pages scanned'));
    expect(h.done, 1);
  });

  testWidgets('a gallery pick is reported and counted; a cancel is not', (
    tester,
  ) async {
    final h = Harness();
    await h.pump(tester);
    await tester.tap(find.text('Many pages'));
    await tester.pump();

    await tester.tap(button('Import from gallery'));
    await tester.pump();
    expect(h.imported, ['/tmp/picked.jpg']);
    expect(find.text('1'), findsOneWidget);

    h.importer.path = null;
    await tester.tap(button('Import from gallery'));
    await tester.pump();
    expect(h.imported, hasLength(1));
  });

  testWidgets('a gallery tap while a shot is in flight is ignored', (
    tester,
  ) async {
    final h = Harness();
    await h.pump(tester);
    h.camera.pictureGate = Completer();

    await tester.tap(button('Take photo'));
    await tester.pump();
    await tester.tap(button('Import from gallery'));
    await tester.pump();
    h.camera.pictureGate!.complete();
    await tester.pump();

    expect(h.importer.picks, 0);
    expect(h.done, 1);
  });

  testWidgets('Done during a pending shot does not end the session twice', (
    tester,
  ) async {
    final h = Harness();
    await h.pump(tester, initialPageCount: 1);
    h.camera.pictureGate = Completer();

    await tester.tap(button('Take photo'));
    await tester.pump();
    await tester.tap(button('Done, 1 page scanned'));
    await tester.pump();
    h.camera.pictureGate!.complete();
    await tester.pump();

    expect(h.captured, hasLength(1));
    expect(h.done, 1);
  });

  testWidgets('in many pages mode the pending page lands before Done', (
    tester,
  ) async {
    final h = Harness();
    await h.pump(tester, initialPageCount: 1);
    await tester.tap(find.text('Many pages'));
    await tester.pump();
    h.camera.pictureGate = Completer();

    await tester.tap(button('Take photo'));
    await tester.pump();
    await tester.tap(button('Done, 1 page scanned'));
    await tester.pump();
    expect(h.done, 0);

    h.camera.pictureGate!.complete();
    await tester.pump();
    await tester.tap(button('Done, 2 pages scanned'));

    expect(h.captured, hasLength(1));
    expect(h.done, 1);
  });

  testWidgets('a second gallery tap while picking opens no second picker', (
    tester,
  ) async {
    final h = Harness();
    await h.pump(tester);
    h.importer.gate = Completer();

    await tester.tap(button('Import from gallery'));
    await tester.pump();
    await tester.tap(button('Import from gallery'));
    await tester.pump();
    h.importer.gate!.complete();
    await tester.pump();

    expect(h.importer.picks, 1);
    expect(h.done, 1);
  });

  testWidgets('the screen fits a 320 wide phone with text x2', (tester) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearAllTestValues);

    await Harness().pump(tester);

    expect(tester.takeException(), isNull);
  });

  testWidgets('denied permission explains, retries and offers import', (
    tester,
  ) async {
    final h = Harness();
    final camera = FakeScanCamera(failure: CameraFailure.permissionDenied);
    await h.pump(tester, camera: camera);

    expect(find.textContaining('Camera access is off'), findsOneWidget);
    await tester.tap(find.text('Import a photo instead'));
    await tester.pump();
    expect(h.imported, hasLength(1));

    camera.failure = null;
    await tester.tap(find.text('Retry'));
    await tester.pump();
    expect(find.byKey(const Key('fake-preview')), findsOneWidget);
  });

  testWidgets('closes the camera when the screen goes away', (tester) async {
    final h = Harness();
    await h.pump(tester);

    await tester.pumpWidget(const SizedBox());

    expect(h.camera.closes, 1);
  });

  testWidgets('pause closes the camera and resume reopens it', (tester) async {
    final h = Harness();
    await h.pump(tester);

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    await tester.pump();
    expect(h.camera.closes, 1);

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();
    expect(h.camera.opens, 2);
    expect(find.byKey(const Key('fake-preview')), findsOneWidget);
  });

  testWidgets('an open that finishes after the screen went away closes', (
    tester,
  ) async {
    final camera = FakeScanCamera(gate: Completer());
    await Harness().pump(tester, camera: camera);

    await tester.pumpWidget(const SizedBox());
    camera.gate!.complete();
    await tester.pump();

    expect(camera.isOpen, isFalse);
  });
}
