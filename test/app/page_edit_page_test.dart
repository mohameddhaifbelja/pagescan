import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pagescan/app/page_edit_page.dart';
import 'package:pagescan/app/startup.dart';
import 'package:pagescan/core/model/corners.dart';
import 'package:pagescan/core/model/norm_point.dart';
import 'package:pagescan/core/model/page_outline.dart';
import 'package:pagescan/core/model/page_size_choice.dart';
import 'package:pagescan/detect/opencv_page_detector.dart';
import 'package:pagescan/flatten/raster_io.dart';
import 'package:pagescan/ui/editor/outline_canvas.dart';
import 'package:pagescan/ui/editor/outline_editor_screen.dart';
import 'package:pagescan/ui/editor/outline_geometry.dart';
import 'package:pagescan/ui/theme/tokens.dart';

import '../ui/app_font.dart';
import 'app_fakes.dart';

void main() {
  late Directory dir;
  late SwitchDetector detector;
  late List<String> calls;

  /// What onConfirm does; it records the call first.
  late Future<void> Function() confirm;

  setUp(() {
    dir = Directory.systemTemp.createTempSync('page_edit');
    detector = SwitchDetector();
    calls = [];
    confirm = () async {};
  });
  tearDown(() => dir.deleteSync(recursive: true));

  Future<void> pump(
    WidgetTester tester, {
    PageOutline? outline,
    String? photoPath,
    bool decoded = true,
    bool settle = true,
    Size size = const Size(390, 844),
    FakeViewPadding bars = FakeViewPadding.zero,
  }) async {
    tester.view
      ..physicalSize = size
      ..devicePixelRatio = 1
      ..padding = bars
      ..viewPadding = bars;
    addTearDown(tester.view.reset);
    final photo = photoPath ?? photoIn(dir, 'shot');
    if (decoded) await tester.runAsync(() => precache(photo));
    await tester.pumpWidget(
      MaterialApp(
        home: PageEditPage(
          photoPath: photo,
          detector: detector,
          outline: outline,
          pageSize: const AutoPageSize(),
          pageLabel: 'Adjust page 2',
          onConfirm: (_, _) {
            calls.add('confirm');
            return confirm();
          },
          onRetake: () => calls.add('retake'),
          onBack: () => calls.add('back'),
        ),
      ),
    );
    settle ? await tester.pumpAndSettle() : await tester.pump();
  }

  const message =
      'Could not look for the page in this photo. Drag the corners yourself.';
  const caption = 'Drag the corners to the page edges';

  /// Waits for real time until [ready] finds something, then settles the frame.
  Future<void> decodeWait(WidgetTester tester, Finder Function() ready) async {
    for (var i = 0; i < 100 && ready().evaluate().isEmpty; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
      await tester.pump();
    }
    await tester.pump();
    await tester.pump();
  }

  double stripTop(WidgetTester tester) => tester
      .getTopLeft(
        find
            .ancestor(of: find.text(message), matching: find.byType(Positioned))
            .first,
      )
      .dy;

  double photoAreaTop(WidgetTester tester) => tester
      .getTopLeft(
        find.byWidgetPredicate(
          (w) => w is ColoredBox && w.color == AppColors.onDarkSurface,
        ),
      )
      .dy;

  Future<void> flatten(WidgetTester tester) async {
    await tester.tap(find.text('Flatten page'));
    await tester.pumpAndSettle();
  }

  testWidgets('looks for the page, then edits what it found', (tester) async {
    await pump(tester);

    expect(detector.calls, 1);
    expect(find.text('Adjust page 2'), findsOneWidget);
    expect(find.text('Edges found for you'), findsOneWidget);
    await flatten(tester);
    expect(calls, ['confirm']);
  });

  testWidgets('a given outline is edited without looking', (tester) async {
    await pump(tester, outline: PageOutline(Corners.inset()));

    expect(detector.calls, 0);
    expect(find.text('Edges found for you'), findsNothing);
  });

  testWidgets('a photo detection cannot read says so and opens the editor', (
    tester,
  ) async {
    detector.failure = UnreadableImageException('shot');

    await pump(tester);

    expect(
      find.text(
        'Could not look for the page in this photo. Drag the corners yourself.',
      ),
      findsOneWidget,
    );
    expect(find.byType(OutlineEditorScreen), findsOneWidget);
  });

  testWidgets('an unreadable photo is logged without its path', (tester) async {
    final logged = <String?>[];
    final original = debugPrint;
    debugPrint = (m, {wrapWidth}) => logged.add(m);
    detector.failure = UnreadableImageException('/secret/shot.jpg');

    await pump(tester);

    debugPrint = original;
    expect(logged, isNotEmpty);
    expect(logged.join(), isNot(contains('/secret')));
  });

  testWidgets('an unreadable photo on find edges again logs no path', (
    tester,
  ) async {
    await pump(tester);
    final flutterHandler = FlutterError.onError;
    final presenter = FlutterError.presentError;
    final printer = debugPrint;
    final logged = <String?>[];
    try {
      FlutterError.presentError = (_) {};
      debugPrint = (m, {wrapWidth}) => logged.add(m);
      installErrorReporting(log: logged.add);
      detector.failure = UnreadableImageException('/secret/shot.jpg');

      await tester.tap(find.bySemanticsLabel('Find edges again'));
      await tester.pumpAndSettle();
    } finally {
      FlutterError.onError = flutterHandler;
      FlutterError.presentError = presenter;
      debugPrint = printer;
    }

    expect(logged, ['Detection could not read the photo.']);
  });

  testWidgets('finding edges again clears a detection message', (tester) async {
    const message =
        'Could not look for the page in this photo. Drag the corners yourself.';
    detector.failure = UnreadableImageException('shot');
    await pump(tester);
    expect(find.text(message), findsOneWidget);
    detector.failure = null;

    await tester.tap(find.bySemanticsLabel('Find edges again'));
    await tester.pumpAndSettle();

    expect(find.text(message), findsNothing);
  });

  group('after a detection message, finding edges again', () {
    const message =
        'Could not look for the page in this photo. Drag the corners yourself.';
    const noPage = 'No page found. Drag the corners yourself.';

    testWidgets('with no page clears it and says none was found', (
      tester,
    ) async {
      detector.failure = UnreadableImageException('shot');
      await pump(tester);
      detector
        ..failure = null
        ..none = true;

      await tester.tap(find.bySemanticsLabel('Find edges again'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));

      expect(find.text(message), findsNothing);
      expect(find.text(noPage), findsOneWidget);
    });

    testWidgets('failing again keeps it', (tester) async {
      detector.failure = UnreadableImageException('shot');
      await pump(tester);

      await tester.tap(find.bySemanticsLabel('Find edges again'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));

      expect(find.text(message), findsOneWidget);
      expect(find.text(noPage), findsOneWidget);
    });
  });

  for (final size in const [Size(320, 568), Size(360, 780), Size(480, 960)]) {
    for (final scale in const [1.0, 2.0]) {
      testWidgets('a message for a photo decoded late sits at its top, '
          '${size.width.round()}x${size.height.round()} x$scale', (
        tester,
      ) async {
        detector.failure = UnreadableImageException('shot');
        tester.platformDispatcher.textScaleFactorTestValue = scale;
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        await tester.runAsync(loadAppFont);
        await pump(
          tester,
          decoded: false,
          settle: false,
          size: size,
          bars: const FakeViewPadding(top: 24, bottom: 48),
        );
        expect(find.byType(OutlineCanvas), findsNothing);

        await decodeWait(tester, () => find.byType(OutlineCanvas));

        expect(stripTop(tester), photoAreaTop(tester));
      });
    }
  }

  group('the message strip at the photo top and clear of the caption', () {
    const widths = [320.0, 360.0, 393.0, 412.0, 430.0, 480.0];
    const heights = [568.0, 640.0, 780.0, 960.0];
    const scales = [1.0, 1.3, 1.5, 2.0];

    for (final state in ['decoded before', 'decoded late', 'never decodes']) {
      testWidgets(state, (tester) async {
        await tester.runAsync(loadAppFont);
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        var n = 0;
        var shown = 0;
        for (final width in widths) {
          for (final height in heights) {
            for (final top in const [24.0, 48.0]) {
              for (final scale in scales) {
                n++;
                final photo = state == 'never decodes'
                    ? (File(
                        '${dir.path}/bad$n.png',
                      )..writeAsStringSync('not a png')).path
                    : photoIn(dir, 'p$n');
                detector.failure = UnreadableImageException('shot');
                tester.platformDispatcher.textScaleFactorTestValue = scale;
                await tester.pumpWidget(const SizedBox());
                await pump(
                  tester,
                  photoPath: photo,
                  decoded: state == 'decoded before',
                  settle: false,
                  size: Size(width, height),
                  bars: FakeViewPadding(top: top, bottom: 48),
                );
                await decodeWait(
                  tester,
                  () => find.byWidgetPredicate(
                    (w) =>
                        w is OutlineCanvas ||
                        (w is Text && w.data == 'Could not open the photo.'),
                  ),
                );

                final why = '$state ${width}x$height top $top x$scale';
                expect(tester.takeException(), isNull, reason: why);
                expect(stripTop(tester), photoAreaTop(tester), reason: why);
                // The editor drops its caption where a usable photo would not fit.
                if (find.text(caption).evaluate().isEmpty) continue;
                shown++;
                expect(
                  tester.getBottomLeft(find.text(caption)).dy,
                  lessThanOrEqualTo(stripTop(tester)),
                  reason: why,
                );
              }
            }
          }
        }
        expect(shown, greaterThan(n ~/ 2));
      }, timeout: const Timeout(Duration(minutes: 10)));
    }
  });

  testWidgets('leaving in the frame that follows the message is safe', (
    tester,
  ) async {
    final gate = Completer<void>();
    detector
      ..gate = gate
      ..failure = UnreadableImageException('shot');
    await pump(tester, decoded: false, settle: false);

    gate.complete();
    await tester.idle();
    await tester.pumpWidget(const SizedBox());

    expect(tester.takeException(), isNull);
  });

  testWidgets('leaving before the photo decodes schedules nothing', (
    tester,
  ) async {
    detector.failure = UnreadableImageException('shot');
    await pump(tester, decoded: false, settle: false);
    await tester.pump();
    expect(find.text(message), findsOneWidget);

    await tester.pumpWidget(const SizedBox());
    await tester.pump();

    expect(tester.takeException(), isNull);
    expect(tester.binding.hasScheduledFrame, isFalse);
  });

  testWidgets('a page rebuilt while finding edges again keeps its shape', (
    tester,
  ) async {
    final shaped = PageOutline(
      Corners.inset(0.2),
      right: const [NormPoint(0.85, 0.5)],
    );
    await pump(tester, outline: shaped);
    await tester.drag(
      find.bySemanticsLabel('Top left corner'),
      const Offset(20, 20),
    );
    await tester.pump();
    final before = tester
        .widget<OutlineCanvas>(find.byType(OutlineCanvas))
        .outline;
    final gate = Completer<void>();
    detector
      ..gate = gate
      ..none = true;

    await tester.tap(find.bySemanticsLabel('Find edges again'));
    await tester.pump();
    await pump(tester, outline: shaped, settle: false);
    gate.complete();
    await tester.pumpAndSettle();

    final after = tester
        .widget<OutlineCanvas>(find.byType(OutlineCanvas))
        .outline;
    expect(after.corners, before.corners);
    expect(after.pointsOn(Side.right), before.pointsOn(Side.right));
  });

  group('finding no page again keeps the side handles', () {
    final curled = PageOutline(
      Corners.inset(0.2),
      right: const [NormPoint(0.85, 0.5)],
    );

    PageOutline shown(WidgetTester tester) =>
        tester.widget<OutlineCanvas>(find.byType(OutlineCanvas)).outline;

    Future<void> findAgain(WidgetTester tester) async {
      detector.none = true;
      await tester.tap(find.bySemanticsLabel('Find edges again'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
    }

    testWidgets('on an untouched outline', (tester) async {
      await pump(tester, outline: curled);

      await findAgain(tester);

      expect(shown(tester).pointsOn(Side.right), hasLength(1));
      expect(find.bySemanticsLabel('Right side handle 1'), findsOneWidget);
    });

    testWidgets('after a corner was dragged', (tester) async {
      await pump(tester, outline: curled);
      await tester.drag(
        find.bySemanticsLabel('Top left corner'),
        const Offset(20, 20),
      );
      await tester.pump();
      final dragged = shown(tester);

      await findAgain(tester);

      expect(shown(tester).corners, dragged.corners);
      expect(shown(tester).pointsOn(Side.right), hasLength(1));
    });
  });

  testWidgets('a detector that breaks is reported and the editor opens', (
    tester,
  ) async {
    detector.failure = StateError('isolate died');

    await pump(tester);

    expect(tester.takeException(), isStateError);
    expect(
      find.text('Could not look for the page. Drag the corners yourself.'),
      findsOneWidget,
    );
    expect(find.byType(OutlineEditorScreen), findsOneWidget);
  });

  testWidgets('a break on detect again is reported as no page found', (
    tester,
  ) async {
    await pump(tester);
    detector.failure = StateError('isolate died');

    await tester.tap(find.bySemanticsLabel('Find edges again'));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isStateError);
    expect(
      find.text('No page found. Drag the corners yourself.'),
      findsOneWidget,
    );
  });

  testWidgets('back works while the page is being looked for', (tester) async {
    detector.gate = Completer<void>();
    final photo = photoIn(dir, 'shot');
    await tester.pumpWidget(
      MaterialApp(
        home: PageEditPage(
          photoPath: photo,
          detector: detector,
          outline: null,
          pageSize: const AutoPageSize(),
          pageLabel: 'Adjust page 1',
          onConfirm: (_, _) async {},
          onRetake: () {},
          onBack: () => calls.add('back'),
        ),
      ),
    );

    await tester.tap(find.bySemanticsLabel('Back'));
    await tester.pump();

    expect(calls, ['back']);
    detector.gate!.complete();
    await tester.pump();
  });

  testWidgets('a photo gone before flattening says retake', (tester) async {
    await pump(tester);
    confirm = () async =>
        throw const FlattenException(FlattenFailure.sourceMissing, 'gone');

    await flatten(tester);

    expect(find.text('The photo is gone. Retake the page.'), findsOneWidget);
  });

  testWidgets('a flatten failure is logged by its reason, not its path', (
    tester,
  ) async {
    await pump(tester);
    final logged = <String?>[];
    final original = debugPrint;
    debugPrint = (m, {wrapWidth}) => logged.add(m);
    confirm = () async => throw const FlattenException(
      FlattenFailure.sourceMissing,
      'cannot open /secret/shot.jpg',
    );

    await flatten(tester);

    debugPrint = original;
    expect(logged.join(), contains('sourceMissing'));
    expect(logged.join(), isNot(contains('/secret')));
  });

  testWidgets('any other save failure is reported and says try again', (
    tester,
  ) async {
    await pump(tester);
    confirm = () async => throw StateError('document gone');

    await flatten(tester);

    expect(tester.takeException(), isStateError);
    expect(find.text('Could not save the page. Try again.'), findsOneWidget);
    expect(find.byType(OutlineEditorScreen), findsOneWidget);
  });

  testWidgets('a photo that cannot be decoded says it is unreadable', (
    tester,
  ) async {
    await pump(tester);
    confirm = () async => throw const FlattenException(
      FlattenFailure.sourceUndecodable,
      'not an image',
    );

    await flatten(tester);

    expect(
      find.text('This photo cannot be read. Retake the page.'),
      findsOneWidget,
    );
  });

  testWidgets('a photo over the pixel cap says so and stays to retry', (
    tester,
  ) async {
    await pump(tester);
    confirm = () async => throw const FlattenException(
      FlattenFailure.sourceTooLarge,
      'over the cap',
    );

    await flatten(tester);

    expect(
      find.text('This photo is too large to flatten. Retake the page.'),
      findsOneWidget,
    );
    expect(find.byType(OutlineEditorScreen), findsOneWidget);
    confirm = () async {};
    await flatten(tester);
    expect(calls, ['confirm', 'confirm']);
  });

  testWidgets('a full disk says so', (tester) async {
    await pump(tester);
    confirm = () async => throw const FileSystemException('No space left');

    await flatten(tester);

    expect(
      find.text(
        'Could not save the page. Check there is free space and try again.',
      ),
      findsOneWidget,
    );
  });

  testWidgets('a failed save is logged by its errno, not its text', (
    tester,
  ) async {
    await pump(tester);
    final logged = <String?>[];
    final original = debugPrint;
    debugPrint = (m, {wrapWidth}) => logged.add(m);
    confirm = () async => throw const FileSystemException(
      'cannot write /secret/flat.jpg',
      '/secret/flat.jpg',
      OSError('No space left on device', 28),
    );

    try {
      await flatten(tester);
    } finally {
      debugPrint = original;
    }
    expect(logged.join(), contains('(errno 28)'));
    expect(logged.join(), isNot(contains('/secret')));
  });

  testWidgets('taps and back while a page saves are ignored', (tester) async {
    await pump(tester);
    final saving = Completer<void>();
    confirm = () => saving.future;

    await tester.tap(find.text('Flatten page'));
    await tester.pump();
    await tester.tap(find.text('Flatten page'), warnIfMissed: false);
    await tester.binding.handlePopRoute();
    await tester.pump();
    saving.complete();
    await tester.pumpAndSettle();

    expect(calls, ['confirm']);
  });

  testWidgets('system back leaves like the back button', (tester) async {
    await pump(tester);

    await tester.binding.handlePopRoute();
    await tester.pump();

    expect(calls, ['back']);
  });

  group('a save message leaves the buttons free', () {
    for (final width in [320.0, 360.0, 393.0, 412.0]) {
      for (final scale in [1.0, 1.3, 1.5, 2.0]) {
        testWidgets('at $width wide, text x$scale', (tester) async {
          await tester.runAsync(loadAppFont);
          await pump(tester);
          tester.view
            ..physicalSize = Size(width, width < 350 ? 568 : 780)
            ..devicePixelRatio = 1;
          tester.platformDispatcher.textScaleFactorTestValue = scale;
          addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
          await tester.pumpAndSettle();
          const message =
              'This photo is too large to flatten. Retake the page.';
          confirm = () async => throw const FlattenException(
            FlattenFailure.sourceTooLarge,
            'over the cap',
          );
          await flatten(tester);

          expectWhole(tester, [message, 'Flatten page']);
          confirm = () async {};
          await tester.tapAt(tester.getCenter(find.text('Flatten page')));
          await tester.pumpAndSettle();
          expect(calls, ['confirm', 'confirm']);
        });
      }
    }
  });

  testWidgets('a save message is announced and can be closed', (tester) async {
    await pump(tester);
    confirm = () async => throw const FileSystemException('No space left');
    await flatten(tester);
    const message =
        'Could not save the page. Check there is free space and try again.';

    final node = tester.getSemantics(find.text(message));
    expect(node.flagsCollection.isLiveRegion, isTrue);
    await tester.tap(find.bySemanticsLabel('Close message'));
    await tester.pumpAndSettle();
    expect(find.text(message), findsNothing);
  });

  Future<void> narrow(WidgetTester tester, double scale) async {
    await tester.runAsync(loadAppFont);
    tester.view.physicalSize = const Size(320, 568);
    tester.platformDispatcher.textScaleFactorTestValue = scale;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await tester.pumpAndSettle();
  }

  testWidgets('a detection message leaves the top corners draggable', (
    tester,
  ) async {
    detector.failure = UnreadableImageException('shot');
    await pump(tester);
    await narrow(tester, 1);
    final corner = find.byKey(handleKey(const CornerHandle(0)));
    final before = tester.getCenter(corner);

    await tester.dragFrom(before, const Offset(30, 30));
    await tester.pumpAndSettle();

    expect(tester.getCenter(corner), isNot(before));
    expect(find.bySemanticsLabel('Close message'), findsOneWidget);
  });

  testWidgets('a message at 320 wide, text x2, keeps off the header', (
    tester,
  ) async {
    await pump(tester);
    await narrow(tester, 2);
    const message = 'Could not save the page. Try again.';
    confirm = () async => throw StateError('document gone');

    await flatten(tester);
    tester.takeException();

    final strip = tester.getRect(
      find
          .ancestor(of: find.text(message), matching: find.byType(Material))
          .first,
    );
    for (final header in [
      find.bySemanticsLabel('Back'),
      find.bySemanticsLabel('Find edges again'),
      find.text('Adjust page 2'),
    ]) {
      expect(
        strip.overlaps(tester.getRect(header)),
        isFalse,
        reason: '$header',
      );
    }
    confirm = () async {};
    await flatten(tester);
    expect(find.text(message), findsNothing);
  });
}
