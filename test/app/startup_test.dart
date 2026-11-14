import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pagescan/app/error_text.dart';
import 'package:pagescan/app/startup.dart';
import 'package:pagescan/flatten/raster_io.dart';
import 'package:pagescan/ui/library/library_screen.dart';
import 'package:pagescan/ui/theme/tokens.dart';

import 'app_harness.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('uncaught framework and async errors are logged', () {
    final flutterHandler = FlutterError.onError;
    final asyncHandler = PlatformDispatcher.instance.onError;
    final presenter = FlutterError.presentError;
    addTearDown(() {
      FlutterError.onError = flutterHandler;
      PlatformDispatcher.instance.onError = asyncHandler;
      FlutterError.presentError = presenter;
    });
    final logged = <String>[];
    final presented = <FlutterErrorDetails>[];
    FlutterError.presentError = presented.add;

    installErrorReporting(log: logged.add);
    FlutterError.onError!(
      FlutterErrorDetails(
        exception: StateError('layout broke'),
        context: ErrorDescription('while saving the page'),
      ),
    );
    final handled = PlatformDispatcher.instance.onError!(
      const FormatException('bad save'),
      StackTrace.empty,
    );

    expect(handled, isTrue);
    expect(presented, hasLength(1));
    expect(logged, [
      allOf(contains('StateError'), contains('while saving the page')),
      contains('FormatException'),
    ]);
  });

  test('uncaught errors are logged without the paths they carry', () {
    final flutterHandler = FlutterError.onError;
    final asyncHandler = PlatformDispatcher.instance.onError;
    final presenter = FlutterError.presentError;
    addTearDown(() {
      FlutterError.onError = flutterHandler;
      PlatformDispatcher.instance.onError = asyncHandler;
      FlutterError.presentError = presenter;
    });
    final logged = <String>[];
    FlutterError.presentError = (_) {};
    const error = FileSystemException('x', '/secret/a.jpg');

    installErrorReporting(log: logged.add);
    FlutterError.onError!(const FlutterErrorDetails(exception: error));
    PlatformDispatcher.instance.onError!(error, StackTrace.empty);

    expect(logged, hasLength(2));
    expect(logged, everyElement(contains('FileSystemException')));
    expect(logged, everyElement(isNot(contains('/secret'))));
  });

  test('uncaught errors log their stack, error code and reason', () {
    final flutterHandler = FlutterError.onError;
    final asyncHandler = PlatformDispatcher.instance.onError;
    final presenter = FlutterError.presentError;
    addTearDown(() {
      FlutterError.onError = flutterHandler;
      PlatformDispatcher.instance.onError = asyncHandler;
      FlutterError.presentError = presenter;
    });
    final logged = <String>[];
    FlutterError.presentError = (_) {};
    final stack = StackTrace.current;

    installErrorReporting(log: logged.add);
    FlutterError.onError!(
      FlutterErrorDetails(
        exception: const FileSystemException(
          'x',
          '/secret/a.jpg',
          OSError('Permission denied', 13),
        ),
        stack: stack,
      ),
    );
    PlatformDispatcher.instance.onError!(
      const FlattenException(
        FlattenFailure.sourceTooLarge,
        'cannot decode /secret/a.jpg',
      ),
      stack,
    );

    expect(logged, hasLength(2));
    expect(logged, everyElement(contains('startup_test.dart')));
    expect(logged.first, contains('13'));
    expect(logged.last, contains('sourceTooLarge'));
    expect(logged, everyElement(isNot(contains('/secret'))));
  });

  test('the bundled font licence is listed', () async {
    registerFontLicence();

    final entries = await LicenseRegistry.licenses.toList();

    final font = entries.where((e) => e.packages.contains('Plus Jakarta Sans'));
    expect(font, hasLength(1));
    expect(
      font.single.paragraphs.map((p) => p.text).join(' '),
      contains('SIL Open Font License'),
    );
  });

  testWidgets('storage that cannot be opened says so instead of hanging', (
    tester,
  ) async {
    final app = await startApp(
      () async => throw const FileSystemException('Read-only file system'),
    );
    await tester.pumpWidget(app);

    expect(tester.takeException(), isA<FileSystemException>());
    expect(
      find.text('pagescan could not open its storage on this phone.'),
      findsOneWidget,
    );
    expect(
      SystemChrome.latestStyle?.systemNavigationBarColor,
      AppColors.ground,
    );
    expect(SystemChrome.latestStyle?.statusBarIconBrightness, Brightness.dark);
  });

  test('a platform error is described by its code, not its message', () {
    final text = describeError(
      PlatformException(code: 'io', message: '/secret/x'),
    );

    expect(text, 'PlatformException (io)');
    expect(text, isNot(contains('/secret')));
  });

  testWidgets('storage that opens shows the library', (tester) async {
    final dir = Directory.systemTemp.createTempSync('startup');
    addTearDown(() => dir.deleteSync(recursive: true));
    final services = AppHarness(dir).coordinator.services;

    await tester.pumpWidget(await startApp(() async => services));
    await tester.pumpAndSettle();

    expect(find.byType(LibraryScreen), findsOneWidget);
  });
}
