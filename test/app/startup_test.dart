import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pagescan/app/startup.dart';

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
      FlutterErrorDetails(exception: StateError('layout broke')),
    );
    final handled = PlatformDispatcher.instance.onError!(
      const FormatException('bad save'),
      StackTrace.empty,
    );

    expect(handled, isTrue);
    expect(presented, hasLength(1));
    expect(logged, [contains('layout broke'), contains('bad save')]);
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
}
