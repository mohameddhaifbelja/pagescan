import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pagescan/app/app_coordinator.dart';
import 'package:pagescan/app/app_services.dart';
import 'package:pagescan/app/pagescan_app.dart';
import 'package:pagescan/core/document_store.dart';
import 'package:pagescan/core/model/corners.dart';
import 'package:pagescan/core/model/doc_page.dart';
import 'package:pagescan/core/model/page_outline.dart';
import 'package:pagescan/core/model/scan_document.dart';

import '../ui/export/export_fakes.dart';
import 'app_fakes.dart';

/// Counts the routes on the app's navigator.
class RouteCount extends NavigatorObserver {
  var depth = 0;
  var pops = 0;

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) => depth++;

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) {
    depth--;
    pops++;
  }

  @override
  void didRemove(Route<dynamic> route, Route<dynamic>? previousRoute) =>
      depth--;
}

/// The whole app on fakes: a store of real files under [dir], a camera handing out [shots].
class AppHarness {
  AppHarness(this.dir, {DocumentStore? store})
    : store = store ?? TempStore(dir);

  final Directory dir;
  final DocumentStore store;
  final flattener = FileFlattener();
  final detector = SwitchDetector();
  final importer = FakeImporter();
  final sharer = FakeSharer();
  final saver = FakeSaver();
  final export = FakeExport();
  final routes = RouteCount();
  final shots = <String>[];
  var tidied = 0;
  late final AppCoordinator coordinator = AppCoordinator(
    AppServices(
      store: store,
      detector: detector,
      flattener: flattener,
      newCamera: () => FakeCamera(() => shots),
      importer: importer,
      export: export.call,
      sharer: sharer,
      saver: saver,
      workspacePreviews: Directory('${dir.path}/previews')..createSync(),
      exportPreviews: Directory('${dir.path}/export-previews')..createSync(),
      libraryPreviews: Directory('${dir.path}/library-previews')..createSync(),
      tidyUp: () async => tidied++,
    ),
  );

  Future<void> pump(WidgetTester tester, {bool settle = true}) async {
    tester.view
      ..physicalSize = const Size(390, 844)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      PagescanApp(coordinator: coordinator, navigatorObservers: [routes]),
    );
    if (settle) await tester.pumpAndSettle();
  }

  /// A photo the next shutter press returns, decoded ahead so the editor shows it at once.
  Future<String> nextShot(WidgetTester tester, String name) async {
    final path = await photo(tester, name);
    shots.add(path);
    return path;
  }

  Future<String> photo(WidgetTester tester, String name) async {
    final path = photoIn(dir, name);
    await tester.runAsync(() => precache(path));
    return path;
  }

  /// Stores a draft named [name] holding pages [ids].
  Future<ScanDocument> seed(String name, List<String> ids) async {
    final doc = await store.create(name: name);
    var withPages = doc;
    for (final id in ids) {
      withPages = withPages.insertPageAfter(
        withPages.pages.length - 1,
        DocPage(
          id: id,
          originalPath: writePng('${dir.path}/$id-original.png'),
          flatPath: writePng('${dir.path}/$id-flat.png'),
          outline: PageOutline(Corners.inset()),
        ),
      );
    }
    return store.save(withPages);
  }

  Future<List<String>> pageIds(String documentId) async => [
    for (final p in (await store.get(documentId))!.pages) p.id,
  ];

  Future<void> tap(WidgetTester tester, Finder finder) async {
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  Future<void> tapText(WidgetTester tester, String text) =>
      tap(tester, find.text(text).last);

  Future<void> tapLabel(WidgetTester tester, String label) =>
      tap(tester, find.bySemanticsLabel(label).last);

  /// Clears snack bars, which cover the editor's buttons while shown.
  Future<void> dismissMessages(WidgetTester tester) async {
    coordinator.messengerKey.currentState!.clearSnackBars();
    await tester.pumpAndSettle();
  }

  /// The system back button.
  Future<void> back(WidgetTester tester) async {
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
  }

  Future<void> shoot(WidgetTester tester) => tapLabel(tester, 'Take photo');
}
