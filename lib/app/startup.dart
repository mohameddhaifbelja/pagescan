import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Logs every uncaught error, from the framework and from async code; framework errors still reach the default presenter.
void installErrorReporting({void Function(String message)? log}) {
  final report = log ?? debugPrint;
  FlutterError.onError = (details) {
    report('Uncaught Flutter error: ${details.exceptionAsString()}');
    FlutterError.presentError(details);
  };
  PlatformDispatcher.instance.onError = (error, stack) {
    report('Uncaught error: $error\n$stack');
    return true;
  };
}

/// Lists the bundled font's SIL Open Font License on the licence page.
void registerFontLicence() => LicenseRegistry.addLicense(() async* {
  yield LicenseEntryWithLineBreaks([
    'Plus Jakarta Sans',
  ], await rootBundle.loadString('assets/fonts/OFL.txt'));
});
