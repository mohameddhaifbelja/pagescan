import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pagescan/testing/fakes.dart';
import 'package:pagescan/ui/library/library_screen.dart';
import 'package:pagescan/ui/theme/app_theme.dart';
import 'package:pagescan/ui/workspace/preview_cache.dart';

import 'seed.dart';

export 'seed.dart';

/// Callbacks the screen fired, in order.
final class Calls {
  final log = <String>[];
}

/// Shows the library for [store] in a [width] x [height] window at [textScale]; [settle] lets the first load finish.
Future<Calls> pumpLibrary(
  WidgetTester tester,
  InMemoryDocumentStore store, {
  double width = 390,
  double height = 844,
  double textScale = 1,
  bool settings = true,
  bool settle = true,
  PreviewCache? previews,
}) async {
  tester.view.physicalSize = Size(width, height) * tester.view.devicePixelRatio;
  addTearDown(tester.view.reset);
  final calls = Calls();
  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.light,
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(
          context,
        ).copyWith(textScaler: TextScaler.linear(textScale)),
        child: child!,
      ),
      home: LibraryScreen(
        store: store,
        clock: () => now,
        onScan: () => calls.log.add('scan'),
        onImport: () => calls.log.add('import'),
        onOpenDocument: (id) => calls.log.add('open $id'),
        onSettings: settings ? () => calls.log.add('settings') : null,
        previews: previews,
      ),
    ),
  );
  if (settle) await tester.pump();
  return calls;
}
