import 'dart:async';
import 'dart:io';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pagescan/core/model/corners.dart';
import 'package:pagescan/core/model/norm_point.dart';
import 'package:pagescan/core/model/page_outline.dart';
import 'package:pagescan/core/page_detector.dart';
import 'package:pagescan/ui/camera/camera_controls.dart';
import 'package:pagescan/ui/camera/camera_screen.dart';
import 'package:pagescan/ui/camera/outline_overlay.dart';
import 'package:pagescan/ui/camera/photo_importer.dart';
import 'package:pagescan/ui/camera/scan_camera.dart';

import '../app_font.dart';

class FakeScanCamera implements ScanCamera {
  FakeScanCamera({this.failure, this.gate});

  CameraFailure? failure;
  Completer<void>? gate;
  bool flashThrows = false;
  bool framesThrow = false;
  bool pictureThrows = false;
  Completer<void>? pictureGate;
  String shotPath = '/tmp/shot.jpg';
  int opens = 0;
  int closes = 0;
  int shots = 0;
  bool isOpen = false;
  ValueChanged<CameraFrame>? onFrame;
  final flashes = <FlashSetting>[];

  bool get streaming => onFrame != null;

  /// Delivers one landscape sensor frame needing a quarter turn, as a Pixel back camera does.
  void emit() => onFrame?.call(
    CameraFrame(
      LumaFrame(bytes: Uint8List(8), width: 4, height: 2, rowStride: 4),
      1,
    ),
  );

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
  Future<void> startFrames(ValueChanged<CameraFrame> onFrame) async {
    if (framesThrow) throw const CameraError(CameraFailure.failed);
    this.onFrame = onFrame;
  }

  @override
  Future<void> stopFrames() async => onFrame = null;

  @override
  Future<void> setFlash(FlashSetting setting) async {
    if (flashThrows) throw const CameraError(CameraFailure.failed);
    flashes.add(setting);
  }

  @override
  Future<String> takePicture() async {
    shots++;
    await pictureGate?.future;
    if (pictureThrows) throw const CameraError(CameraFailure.failed);
    return shotPath;
  }

  @override
  Future<void> close() async {
    closes++;
    onFrame = null;
    isOpen = false;
  }
}

class GatedDetector implements PageDetector {
  PageOutline? outline;
  Completer<void>? gate;
  int frameCalls = 0;
  bool throws = false;

  @override
  Future<PageOutline?> detect(String imagePath) async => outline;

  @override
  Future<PageOutline?> detectFrame(LumaFrame frame) async {
    frameCalls++;
    await gate?.future;
    if (throws) throw const FormatException('bad frame /secret/a.jpg');
    return outline;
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

PageOutline square(double inset) => PageOutline(
  Corners(
    topLeft: NormPoint(inset, inset),
    topRight: NormPoint(1 - inset, inset),
    bottomRight: NormPoint(1 - inset, 1 - inset),
    bottomLeft: NormPoint(inset, 1 - inset),
  ),
);

class Harness {
  final camera = FakeScanCamera();
  final detector = GatedDetector();
  final importer = FakeImporter();
  final captured = <String>[];
  final imported = <String>[];
  var done = 0;
  var closed = 0;
  var pops = 0;

  Future<void> pump(
    WidgetTester tester, {
    FakeScanCamera? camera,
    int initialPageCount = 0,
    Future<bool> Function(int photos)? confirmLeave,
  }) async {
    await tester.pumpWidget(
      MaterialApp(
        home: CameraScreen(
          confirmLeave: confirmLeave,
          detector: detector,
          camera: camera ?? this.camera,
          importer: importer,
          initialPageCount: initialPageCount,
          onCaptured: captured.add,
          onImported: imported.add,
          onDone: () => done++,
          onClose: () => closed++,
        ),
      ),
    );
    await tester.pump();
  }

  /// Emits a frame, lets the detection finish, then builds its result.
  Future<void> frame(WidgetTester tester) async {
    camera.emit();
    await tester.pump();
    await tester.pump();
  }

  /// The camera pushed over a library route; Close and Done each pop it, as the app wires them.
  Future<void> pumpOverLibrary(
    WidgetTester tester, {
    CaptureMode mode = CaptureMode.single,
  }) async {
    final navigator = GlobalKey<NavigatorState>();
    await tester.pumpWidget(
      MaterialApp(
        navigatorKey: navigator,
        navigatorObservers: [_PopCounter(() => pops++)],
        home: const Text('library'),
      ),
    );
    navigator.currentState!.push(
      MaterialPageRoute<void>(
        builder: (context) => CameraScreen(
          camera: camera,
          detector: detector,
          importer: importer,
          onCaptured: captured.add,
          onImported: imported.add,
          onDone: () {
            done++;
            Navigator.pop(context);
          },
          onClose: () {
            closed++;
            Navigator.pop(context);
          },
        ),
      ),
    );
    await tester.pumpAndSettle();
    if (mode == CaptureMode.multiple) {
      await tester.tap(find.text('Many pages'));
      await tester.pump();
    }
  }
}

class _PopCounter extends NavigatorObserver {
  _PopCounter(this.onPop);

  final VoidCallback onPop;

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) => onPop();
}

/// A real temp file standing in for a photo, so deletion can be checked.
File tempPhoto() {
  final dir = Directory.systemTemp.createTempSync('camera-screen');
  addTearDown(() => dir.deleteSync(recursive: true));
  return File('${dir.path}/photo.jpg')..writeAsBytesSync([1]);
}

Finder button(String label) => find.bySemanticsLabel(label);

/// The debugPrint lines [body] writes.
Future<List<String?>> logsOf(Future<void> Function() body) async {
  final logged = <String?>[];
  final print = debugPrint;
  debugPrint = (message, {wrapWidth}) => logged.add(message);
  try {
    await body();
  } finally {
    debugPrint = print;
  }
  return logged;
}

void main() {
  setUpAll(loadAppFont);

  testWidgets('draws the outline on the first detection and follows it', (
    tester,
  ) async {
    final h = Harness()..detector.outline = square(0.1);
    await h.pump(tester);
    expect(find.byType(PageOutlineOverlay), findsNothing);

    await h.frame(tester);
    final overlay = find.byType(PageOutlineOverlay);
    expect(tester.widget<PageOutlineOverlay>(overlay).outline, square(0.1));
    expect(find.text('Looking for a page'), findsOneWidget);

    h.detector.outline = square(0.11);
    await h.frame(tester);
    final followed = tester.widget<PageOutlineOverlay>(overlay).outline;
    expect(followed.corners.topLeft.x, greaterThan(0.1));
  });

  testWidgets('a new page replaces the shown one on its third detection', (
    tester,
  ) async {
    final h = Harness()..detector.outline = square(0.1);
    await h.pump(tester);
    await h.frame(tester);
    PageOutline shown() => tester
        .widget<PageOutlineOverlay>(find.byType(PageOutlineOverlay))
        .outline;

    h.detector.outline = square(0.25);
    for (var i = 0; i < 2; i++) {
      await tester.pump(const Duration(milliseconds: 100));
      await h.frame(tester);
      expect(shown(), square(0.1));
    }
    await tester.pump(const Duration(milliseconds: 100));
    await h.frame(tester);
    expect(shown(), square(0.25));
  });

  testWidgets('noisy hits between misses and an outlier still find the page', (
    tester,
  ) async {
    final h = Harness();
    await h.pump(tester);
    final script = [
      square(0.1),
      null,
      square(0.108),
      square(0.3),
      null,
      square(0.095),
      null,
      square(0.104),
    ];
    for (final outline in script) {
      h.detector.outline = outline;
      await h.frame(tester);
      final shown = tester
          .widget<PageOutlineOverlay>(find.byType(PageOutlineOverlay))
          .outline;
      expect((shown.corners.topLeft.x - 0.1).abs(), lessThan(0.01));
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(find.text('Page found. Hold steady'), findsOneWidget);
  });

  testWidgets('a missed frame keeps the outline; a longer miss removes it', (
    tester,
  ) async {
    final h = Harness()..detector.outline = square(0.1);
    await h.pump(tester);
    await h.frame(tester);

    h.detector.outline = null;
    await h.frame(tester);
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byType(PageOutlineOverlay), findsOneWidget);

    h.detector.outline = square(0.1);
    await h.frame(tester);
    h.detector.outline = null;
    for (var i = 0; i < 4; i++) {
      await h.frame(tester);
      await tester.pump(const Duration(milliseconds: 150));
    }
    expect(find.byType(PageOutlineOverlay), findsNothing);
  });

  testWidgets('a hand-held page is found despite a miss and some shake', (
    tester,
  ) async {
    final h = Harness()..detector.outline = square(0.1);
    await h.pump(tester);
    await h.frame(tester);
    await tester.pump(const Duration(milliseconds: 150));

    h.detector.outline = null;
    await h.frame(tester);
    await tester.pump(const Duration(milliseconds: 150));
    h.detector.outline = square(0.13);
    await h.frame(tester);
    await tester.pump(const Duration(milliseconds: 150));
    expect(find.text('Page found. Hold steady'), findsOneWidget);

    h.detector.outline = null;
    await h.frame(tester);
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Page found. Hold steady'), findsOneWidget);
  });

  testWidgets('a hit after a miss finishes a hold that ran out meanwhile', (
    tester,
  ) async {
    final h = Harness()..detector.outline = square(0.1);
    await h.pump(tester);
    await h.frame(tester);
    await tester.pump(const Duration(milliseconds: 380));
    h.detector.outline = null;
    await h.frame(tester);
    await tester.pump(const Duration(milliseconds: 50));
    h.detector.outline = square(0.1);
    await h.frame(tester);
    expect(find.text('Page found. Hold steady'), findsOneWidget);
  });

  testWidgets('strictly alternating hits and misses still find the page', (
    tester,
  ) async {
    final h = Harness();
    await h.pump(tester);
    for (var i = 0; i < 6; i++) {
      h.detector.outline = i.isEven ? square(0.1) : null;
      await h.frame(tester);
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(find.text('Page found. Hold steady'), findsOneWidget);
  });

  testWidgets('one stray detection never reports the page as found', (
    tester,
  ) async {
    final h = Harness()..detector.outline = square(0.1);
    await h.pump(tester);
    await h.frame(tester);
    h.detector.outline = null;
    for (var i = 0; i < 12; i++) {
      await h.frame(tester);
      await tester.pump(const Duration(milliseconds: 50));
      expect(find.text('Page found. Hold steady'), findsNothing);
    }
  });

  testWidgets('other regions that never agree lose the page', (tester) async {
    final h = Harness()..detector.outline = square(0.1);
    await h.pump(tester);
    for (var i = 0; i < 6; i++) {
      await h.frame(tester);
      await tester.pump(const Duration(milliseconds: 100));
    }
    for (var i = 0; i < 5; i++) {
      h.detector.outline = i.isEven ? square(0.3) : square(0.45);
      await h.frame(tester);
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(find.byType(PageOutlineOverlay), findsNothing);
    expect(find.text('Looking for a page'), findsOneWidget);
  });

  testWidgets('one sighting then other regions is not Page found', (
    tester,
  ) async {
    final h = Harness()..detector.outline = square(0.1);
    await h.pump(tester);
    await h.frame(tester);
    for (var i = 1; i <= 5; i++) {
      await tester.pump(const Duration(milliseconds: 100));
      h.detector.outline = i.isEven ? square(0.3) : square(0.45);
      await h.frame(tester);
      if (i >= 4) expect(find.text('Page found. Hold steady'), findsNothing);
    }
  });

  testWidgets('returning from a covering route shows no old outline', (
    tester,
  ) async {
    final h = Harness()..detector.outline = square(0.1);
    await h.pumpOverLibrary(tester);
    await h.frame(tester);
    await tester.pump(const Duration(milliseconds: 450));
    final nav = tester.state<NavigatorState>(find.byType(Navigator));
    nav.push(MaterialPageRoute<void>(builder: (_) => const Text('editor')));
    await tester.pumpAndSettle();
    nav.pop();
    await tester.pumpAndSettle();
    expect(find.byType(PageOutlineOverlay), findsNothing);
    expect(find.text('Looking for a page'), findsOneWidget);
  });

  testWidgets('draws the corner dots where the page sits on screen', (
    tester,
  ) async {
    final h = Harness()..detector.outline = square(0);
    await h.pump(tester);
    await h.frame(tester);

    final box = tester.getRect(find.byType(PageOutlineOverlay));
    // The sensor's top-left is the upright top-right; the 3:4 preview covers a wider box, cropped top and bottom.
    final top = (box.height - 400 * box.width / 300) / 2;
    expect(
      find.byType(PageOutlineOverlay),
      paints
        ..path()
        ..path()
        ..path()
        ..circle(x: box.width, y: top, radius: 14)
        ..circle(x: box.width, y: top, radius: 10),
    );
  });

  testWidgets('an off-centre page on a landscape sensor lands upright', (
    tester,
  ) async {
    final h = Harness()
      ..detector.outline = PageOutline(
        Corners(
          topLeft: NormPoint(0.125, 0.25),
          topRight: NormPoint(0.5, 0.125),
          bottomRight: NormPoint(0.625, 0.75),
          bottomLeft: NormPoint(0.25, 0.625),
        ),
      );
    await h.pump(tester);
    await h.frame(tester);

    final box = tester.getRect(find.byType(PageOutlineOverlay));
    final scale = max(box.width / 300, box.height / 400);
    final (width, height) = (300 * scale, 400 * scale);
    Offset at(double x, double y) => Offset(
      (box.width - width) / 2 + x * width,
      (box.height - height) / 2 + y * height,
    );
    // Turned a quarter clockwise, sensor (x, y) stands upright at (1 - y, x).
    final dots = [
      at(0.75, 0.125),
      at(0.875, 0.5),
      at(0.25, 0.625),
      at(0.375, 0.25),
    ];
    var painted = paints
      ..path()
      ..path()
      ..path();
    for (final dot in dots) {
      painted = painted
        ..circle(x: dot.dx, y: dot.dy, radius: 14)
        ..circle(x: dot.dx, y: dot.dy, radius: 10);
    }
    expect(find.byType(PageOutlineOverlay), painted);
  });

  testWidgets('the status pill waits for a steady page and does not flicker', (
    tester,
  ) async {
    final h = Harness()..detector.outline = square(0.1);
    await h.pump(tester);
    expect(find.text('Looking for a page'), findsOneWidget);

    await h.frame(tester);
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.text('Looking for a page'), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Page found. Hold steady'), findsOneWidget);

    h.detector.outline = null;
    await h.frame(tester);
    await tester.pump(const Duration(milliseconds: 200));
    h.detector.outline = square(0.1);
    await h.frame(tester);
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('Page found. Hold steady'), findsOneWidget);

    h.detector.outline = null;
    await h.frame(tester);
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.text('Looking for a page'), findsOneWidget);
    expect(find.byType(PageOutlineOverlay), findsNothing);
  });

  testWidgets('a page that keeps moving is not reported as found', (
    tester,
  ) async {
    final h = Harness();
    await h.pump(tester);

    for (var i = 0; i < 5; i++) {
      h.detector.outline = square(0.05 + i * 0.05);
      await h.frame(tester);
      await tester.pump(const Duration(milliseconds: 200));
    }

    expect(find.text('Looking for a page'), findsOneWidget);
  });

  testWidgets('a page drifting slowly is not reported as found', (
    tester,
  ) async {
    final h = Harness();
    await h.pump(tester);

    for (var i = 0; i < 8; i++) {
      h.detector.outline = square(0.05 + i * 0.015);
      await h.frame(tester);
      await tester.pump(const Duration(milliseconds: 100));
    }

    expect(find.text('Looking for a page'), findsOneWidget);
  });

  testWidgets('a failing detector loses the page instead of freezing it', (
    tester,
  ) async {
    final h = Harness()..detector.outline = square(0.1);
    await h.pump(tester);
    await h.frame(tester);
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('Page found. Hold steady'), findsOneWidget);

    h.detector.throws = true;
    await h.frame(tester);
    await h.frame(tester);
    await tester.pump(const Duration(milliseconds: 600));

    expect(find.text('Looking for a page'), findsOneWidget);
    expect(find.byType(PageOutlineOverlay), findsNothing);
  });

  testWidgets('camera and detector failures log without paths', (tester) async {
    final h = Harness()
      ..camera.framesThrow = true
      ..detector.throws = true;
    final logged = await logsOf(() async {
      await h.pump(tester);
      h.camera.framesThrow = false;
      await tester.pumpWidget(const SizedBox());
      await h.pump(tester);
      await h.frame(tester);
      await h.frame(tester);
    });

    expect(logged, [
      'Camera frames failed: failed',
      'Page detection failed: FormatException',
    ]);
  });

  testWidgets('drops frames while a detection is in flight', (tester) async {
    final h = Harness()..detector.gate = Completer();
    await h.pump(tester);

    await h.frame(tester);
    await h.frame(tester);
    await h.frame(tester);
    expect(h.detector.frameCalls, 1);

    h.detector.gate!.complete();
    await tester.pump();
    await h.frame(tester);
    expect(h.detector.frameCalls, 2);
  });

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

  testWidgets('flash cycles off, auto, on', (tester) async {
    final h = Harness();
    await h.pump(tester);

    await tester.tap(button('Flash off'));
    await tester.pump();
    await tester.tap(button('Flash auto'));
    await tester.pump();

    expect(h.camera.flashes, [FlashSetting.auto, FlashSetting.on]);
    expect(button('Flash on'), findsOneWidget);
  });

  testWidgets('a flash the camera refuses disables the button', (tester) async {
    final h = Harness()..camera.flashThrows = true;
    await h.pump(tester);

    await tester.tap(button('Flash off'));
    await tester.pump();
    h.camera.flashThrows = false;
    await tester.tap(button('Flash unavailable'));
    await tester.pump();

    expect(h.camera.flashes, isEmpty);
  });

  testWidgets('a flash refused on reopen disables flash, not the camera', (
    tester,
  ) async {
    final h = Harness();
    await h.pump(tester);
    await tester.tap(button('Flash off'));
    await tester.pump();

    h.camera.flashThrows = true;
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();

    expect(find.byKey(const Key('fake-preview')), findsOneWidget);
    expect(button('Flash unavailable'), findsOneWidget);
  });

  testWidgets('the shutter shows and announces a shot in flight', (
    tester,
  ) async {
    final h = Harness();
    await h.pump(tester);
    h.camera.pictureGate = Completer();

    await tester.tap(button('Take photo'));
    await tester.pump();

    expect(button('Taking photo'), findsOneWidget);
    expect(
      find.descendant(
        of: find.byType(ShutterButton),
        matching: find.byType(CircularProgressIndicator),
      ),
      findsOneWidget,
    );
    expect(tester.takeAnnouncements().map((a) => a.message), ['Taking photo']);
    expect(
      tester
          .widget<Opacity>(
            find.descendant(
              of: find.byType(ShutterButton),
              matching: find.byType(Opacity),
            ),
          )
          .opacity,
      1,
    );

    h.camera.pictureGate!.complete();
    await tester.pump();
    expect(button('Take photo'), findsOneWidget);
  });

  testWidgets('a failed capture tells the user and leaves the shutter ready', (
    tester,
  ) async {
    final h = Harness();
    await h.pump(tester);
    h.camera.pictureThrows = true;

    await tester.tap(button('Take photo'));
    await tester.pump();

    expect(find.text('Could not take the picture.'), findsOneWidget);
    expect(button('Take photo'), findsOneWidget);
    expect(h.captured, isEmpty);

    h.camera.pictureThrows = false;
    await tester.tap(button('Take photo'));
    await tester.pump();
    expect(h.captured, ['/tmp/shot.jpg']);
  });

  testWidgets('two taps before the next frame take one photo', (tester) async {
    final h = Harness();
    await h.pump(tester);
    h.camera.pictureGate = Completer();

    await tester.tap(button('Take photo'));
    await tester.tap(button('Take photo'));
    h.camera.pictureGate!.complete();
    await tester.pump();

    expect(h.camera.shots, 1);
    expect(h.captured, hasLength(1));
  });

  testWidgets('a gallery pick does not show a photo being taken', (
    tester,
  ) async {
    final h = Harness();
    await h.pump(tester);
    h.importer.gate = Completer();

    await tester.tap(button('Import from gallery'));
    await tester.pump();

    expect(button('Taking photo'), findsNothing);
    expect(find.byType(CircularProgressIndicator), findsNothing);
    h.importer.gate!.complete();
    await tester.pump();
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

  for (final mode in CaptureMode.values) {
    testWidgets('Close during a pending shot ends once, ${mode.name}', (
      tester,
    ) async {
      final h = Harness();
      final photo = tempPhoto();
      h.camera
        ..shotPath = photo.path
        ..pictureGate = Completer();
      await h.pumpOverLibrary(tester, mode: mode);

      await tester.tap(button('Take photo'));
      await tester.pump();
      await tester.tap(button('Close camera'));
      await tester.pump();
      h.camera.pictureGate!.complete();
      await tester.pumpAndSettle();

      expect(h.closed, 1);
      expect(h.pops, 1);
      expect(find.text('library'), findsOneWidget);
      expect(h.captured, isEmpty);
      expect(h.done, 0);
      expect(photo.existsSync(), isFalse);
    });
  }

  testWidgets('system back during a pending shot drops the late photo', (
    tester,
  ) async {
    final h = Harness();
    final photo = tempPhoto();
    h.camera
      ..shotPath = photo.path
      ..pictureGate = Completer();
    await h.pumpOverLibrary(tester);

    await tester.tap(button('Take photo'));
    await tester.pump();
    await tester.binding.handlePopRoute();
    await tester.pump();
    h.camera.pictureGate!.complete();
    await tester.pumpAndSettle();

    expect(h.pops, 1);
    expect(find.text('library'), findsOneWidget);
    expect(h.captured, isEmpty);
    expect(h.done, 0);
    expect(photo.existsSync(), isFalse);
  });

  testWidgets('a shot landing after the screen went away is deleted', (
    tester,
  ) async {
    final h = Harness();
    final photo = tempPhoto();
    await h.pump(tester);
    h.camera
      ..shotPath = photo.path
      ..pictureGate = Completer();

    await tester.tap(button('Take photo'));
    await tester.pump();
    await tester.pumpWidget(const SizedBox());
    h.camera.pictureGate!.complete();
    await tester.pump();

    expect(h.captured, isEmpty);
    expect(photo.existsSync(), isFalse);
  });

  testWidgets('a dropped photo that cannot be deleted logs why, not where', (
    tester,
  ) async {
    final h = Harness();
    await h.pump(tester);
    h.camera
      ..shotPath = '/secret/scans/missing.jpg'
      ..pictureGate = Completer();

    final logged = await logsOf(() async {
      await tester.tap(button('Take photo'));
      await tester.pump();
      await tester.pumpWidget(const SizedBox());
      h.camera.pictureGate!.complete();
      await tester.pump();
    });

    expect(logged, [
      'Dropped photo not deleted: PathNotFoundException (errno 2)',
    ]);
  });

  testWidgets('a gallery pick returning after Close reports nothing', (
    tester,
  ) async {
    final h = Harness();
    final photo = tempPhoto();
    h.importer
      ..path = photo.path
      ..gate = Completer();
    await h.pumpOverLibrary(tester);

    await tester.tap(button('Import from gallery'));
    await tester.pump();
    await tester.tap(button('Close camera'));
    await tester.pump();
    h.importer.gate!.complete();
    await tester.pumpAndSettle();

    expect(h.pops, 1);
    expect(h.imported, isEmpty);
    expect(h.done, 0);
    expect(photo.existsSync(), isFalse);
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
    expect(tester.getRect(button('Flash off')).right, lessThanOrEqualTo(320));
  });

  testWidgets('a keyboard left open by the last screen does not squeeze it', (
    tester,
  ) async {
    await Harness().pump(tester);
    // Android drops the bottom bar from padding, not viewPadding, under a keyboard.
    tester.view
      ..padding = const FakeViewPadding(bottom: 144)
      ..viewPadding = const FakeViewPadding(bottom: 144);
    addTearDown(tester.view.reset);
    await tester.pump();
    final shutter = tester.getRect(button('Take photo'));

    tester.view
      ..viewInsets = const FakeViewPadding(bottom: 900)
      ..padding = FakeViewPadding.zero;
    await tester.pump();

    expect(tester.takeException(), isNull);
    expect(tester.getRect(button('Take photo')), shutter);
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

  testWidgets('Close reports once even when the screen stays up', (
    tester,
  ) async {
    final h = Harness();
    await h.pump(tester);

    await tester.tap(button('Close camera'));
    await tester.pump();
    await tester.tap(button('Close camera'));
    await tester.pump();

    expect(h.closed, 1);
  });

  testWidgets('Close with photos taken asks first; Keep stays usable', (
    tester,
  ) async {
    final h = Harness();
    final asked = <int>[];
    var answer = false;
    await h.pump(
      tester,
      initialPageCount: 2,
      confirmLeave: (photos) async {
        asked.add(photos);
        return answer;
      },
    );
    await tester.tap(find.text('Many pages'));
    await tester.pump();
    await tester.tap(button('Take photo'));
    await tester.pump();

    await tester.tap(button('Close camera'));
    await tester.pump();
    expect(asked, [1]);
    expect(h.closed, 0);
    await tester.tap(button('Take photo'));
    await tester.pump();
    expect(h.captured, hasLength(2));

    answer = true;
    await tester.tap(button('Close camera'));
    await tester.pump();
    expect(asked, [1, 2]);
    expect(h.closed, 1);
  });

  testWidgets('system back with photos taken asks first', (tester) async {
    final h = Harness();
    final asked = <int>[];
    await h.pump(
      tester,
      confirmLeave: (photos) async {
        asked.add(photos);
        return false;
      },
    );
    await tester.tap(find.text('Many pages'));
    await tester.pump();
    await tester.tap(button('Take photo'));
    await tester.pump();

    await tester.binding.handlePopRoute();
    await tester.pump();

    expect(asked, [1]);
    expect(h.closed, 0);
    expect(find.byType(CameraScreen), findsOneWidget);
  });

  testWidgets('Close with no photos taken does not ask', (tester) async {
    final h = Harness();
    final asked = <int>[];
    await h.pump(
      tester,
      initialPageCount: 3,
      confirmLeave: (photos) async {
        asked.add(photos);
        return false;
      },
    );

    await tester.tap(button('Close camera'));
    await tester.pump();

    expect(asked, isEmpty);
    expect(h.closed, 1);
  });

  testWidgets('frames stop when the screen goes away', (tester) async {
    final h = Harness();
    await h.pump(tester);
    expect(h.camera.streaming, isTrue);

    await tester.pumpWidget(const SizedBox());

    expect(h.camera.streaming, isFalse);
    expect(h.camera.closes, 1);
  });

  testWidgets('frames stop while another route covers the camera', (
    tester,
  ) async {
    final h = Harness();
    await h.pump(tester);

    final navigator = tester.state<NavigatorState>(find.byType(Navigator));
    navigator.push(MaterialPageRoute<void>(builder: (_) => const SizedBox()));
    await tester.pumpAndSettle();
    expect(h.camera.streaming, isFalse);

    navigator.pop();
    await tester.pumpAndSettle();
    expect(h.camera.streaming, isTrue);
  });

  testWidgets('pause closes the camera and resume reopens it with frames', (
    tester,
  ) async {
    final h = Harness();
    await h.pump(tester);

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    await tester.pump();
    expect(h.camera.closes, 1);
    expect(h.camera.streaming, isFalse);

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();
    expect(h.camera.opens, 2);
    expect(h.camera.streaming, isTrue);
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
