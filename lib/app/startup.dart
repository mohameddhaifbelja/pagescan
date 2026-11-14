import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../flatten/raster_io.dart';
import '../ui/theme/app_theme.dart';
import '../ui/theme/tokens.dart';
import 'app_coordinator.dart';
import 'app_services.dart';
import 'pagescan_app.dart';

/// Logs every uncaught error by type, code, context and stack, never its message, which can hold file paths; debug builds also present framework errors.
void installErrorReporting({void Function(String message)? log}) {
  final report = log ?? debugPrint;
  FlutterError.onError = (details) {
    final context = details.context?.toDescription() ?? '';
    final error = _describe(details.exception);
    report('Uncaught Flutter error: $error $context\n${details.stack ?? ''}');
    if (kDebugMode) FlutterError.presentError(details);
  };
  PlatformDispatcher.instance.onError = (error, stack) {
    report('Uncaught error: ${_describe(error)}\n$stack');
    return true;
  };
}

/// The error's type, with an OS error code or flatten reason; never message text, which can hold file paths.
String _describe(Object error) => switch (error) {
  FileSystemException(:final osError?) =>
    '${error.runtimeType} (errno ${osError.errorCode})',
  FlattenException(:final reason) => '${error.runtimeType} (${reason.name})',
  _ => '${error.runtimeType}',
};

/// Lists the bundled font's SIL Open Font License on the licence page.
void registerFontLicence() => LicenseRegistry.addLicense(() async* {
  yield LicenseEntryWithLineBreaks([
    'Plus Jakarta Sans',
  ], await rootBundle.loadString('assets/fonts/OFL.txt'));
});

/// The app on the services [open] gives; when they cannot be opened, the failure is reported and a screen says so.
Future<Widget> startApp(Future<AppServices> Function() open) async {
  try {
    return PagescanApp(coordinator: AppCoordinator(await open()));
  } catch (e, stack) {
    FlutterError.reportError(
      FlutterErrorDetails(
        exception: e,
        stack: stack,
        library: 'pagescan',
        context: ErrorDescription('while opening storage'),
      ),
    );
    return const _StorageFailed();
  }
}

class _StorageFailed extends StatelessWidget {
  const _StorageFailed();

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'pagescan',
    theme: AppTheme.light,
    home: Scaffold(
      body: SafeArea(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(AppSpace.s24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  'pagescan could not open its storage on this phone.',
                  style: AppType.title,
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: AppSpace.s12),
                Text(
                  'Check there is free space, then close pagescan and open it again.',
                  style: AppType.body,
                  textAlign: TextAlign.center,
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}
