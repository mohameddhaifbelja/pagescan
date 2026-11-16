import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pagescan/app/page_edit_page.dart';
import 'package:pagescan/core/model/page_size.dart';
import 'package:pagescan/core/model/page_size_choice.dart';
import 'package:pagescan/ui/camera/camera_screen.dart';
import 'package:pagescan/ui/camera/photo_importer.dart';
import 'package:pagescan/ui/editor/outline_editor_screen.dart';
import 'package:pagescan/ui/export/review_export_screen.dart';
import 'package:pagescan/ui/library/library_screen.dart';
import 'package:pagescan/ui/theme/app_theme.dart';
import 'package:pagescan/ui/workspace/workspace_screen.dart';

import '../ui/app_font.dart';
import '../ui/workspace/finders.dart';
import 'app_fakes.dart';
import 'app_harness.dart';

void main() {
  late Directory dir;
  late AppHarness h;

  setUp(() {
    dir = Directory.systemTemp.createTempSync('app_batch');
    h = AppHarness(dir);
  });
  tearDown(() => dir.deleteSync(recursive: true));

  TempStore store() => h.store as TempStore;

  /// Opens the camera from the library in Many pages and takes [names].
  Future<List<String>> shootMany(
    WidgetTester tester,
    List<String> names,
  ) async {
    await h.pump(tester);
    final shots = [for (final n in names) await h.nextShot(tester, n)];
    await h.tapText(tester, 'Scan a page');
    await h.tap(tester, find.text('Many pages').last);
    for (final _ in names) {
      await h.shoot(tester);
    }
    return shots;
  }

  Finder done(int pages) => find.bySemanticsLabel(
    'Done, $pages ${pages == 1 ? 'page' : 'pages'} scanned',
  );

  PageSizeChoice editorSize(WidgetTester tester) => tester
      .widget<OutlineEditorScreen>(find.byType(OutlineEditorScreen))
      .initialPageSize;

  testWidgets('many pages are edited in turn and stored in order', (
    tester,
  ) async {
    final shots = await shootMany(tester, ['a', 'b', 'c']);
    await h.tap(tester, done(3));

    expect(find.text('Adjust page 1'), findsOneWidget);
    await h.tapText(tester, 'Letter');
    await h.tapText(tester, 'Flatten page');
    expect(find.text('Adjust page 2'), findsOneWidget);
    expect(editorSize(tester), const FixedPageSize(Letter()));
    await h.tapText(tester, 'Flatten page');
    expect(find.text('Adjust page 3'), findsOneWidget);
    await h.tapText(tester, 'Flatten page');

    expect(find.byType(WorkspaceScreen), findsOneWidget);
    expect(h.routes.depth, 2);
    expect([for (final f in h.flattener.flattened) f.source], shots);
    final docs = await h.store.list();
    expect(docs, hasLength(1));
    expect(
      [for (final p in docs.single.pages) p.flatPath],
      [for (final f in h.flattener.flattened) f.output],
    );
  });

  testWidgets('Done reported twice hands the photos over once', (tester) async {
    await shootMany(tester, ['a', 'b', 'c']);

    // The navigator absorbs a second tap once a route changes, so the camera's callback is called twice directly.
    tester.widget<CameraScreen>(find.byType(CameraScreen))
      ..onDone()
      ..onDone();
    await tester.pumpAndSettle();
    for (var page = 1; page <= 3; page++) {
      expect(find.text('Adjust page $page'), findsOneWidget);
      await h.tapText(tester, 'Flatten page');
    }

    expect(find.byType(WorkspaceScreen), findsOneWidget);
    expect(h.flattener.flattened, hasLength(3));
  });

  group('photos not made into pages yet', () {
    testWidgets('Close asks; Keep stays on the camera with the photos', (
      tester,
    ) async {
      final shots = await shootMany(tester, ['a', 'b']);

      await h.tapLabel(tester, 'Close camera');
      expect(find.text('Discard 2 photos?'), findsOneWidget);
      expect(find.text('They are not pages yet.'), findsOneWidget);
      await h.tapText(tester, 'Keep');

      expect(find.byType(CameraScreen), findsOneWidget);
      expect(shots.every((s) => File(s).existsSync()), isTrue);
    });

    testWidgets('system back on the question keeps the photos', (tester) async {
      final shots = await shootMany(tester, ['a', 'b']);

      await h.tapLabel(tester, 'Close camera');
      await h.back(tester);

      expect(find.text('Discard 2 photos?'), findsNothing);
      expect(find.byType(CameraScreen), findsOneWidget);
      expect(shots.every((s) => File(s).existsSync()), isTrue);
    });

    testWidgets('Close then Discard deletes them and leaves the camera', (
      tester,
    ) async {
      final shots = await shootMany(tester, ['a', 'b']);
      final popsBefore = h.routes.pops;

      await h.tapLabel(tester, 'Close camera');
      await h.tapText(tester, 'Discard');

      expect(find.byType(LibraryScreen), findsOneWidget);
      expect(h.routes.pops - popsBefore, 2, reason: 'the dialog, the camera');
      expect(shots.any((s) => File(s).existsSync()), isFalse);
    });

    testWidgets('a dropped photo that stays is logged by its errno', (
      tester,
    ) async {
      final shots = await shootMany(tester, ['a', 'b']);
      final logged = <String?>[];
      final printer = debugPrint;
      Process.runSync('chmod', ['555', dir.path]);
      try {
        debugPrint = (m, {wrapWidth}) => logged.add(m);
        await h.tapLabel(tester, 'Close camera');
        await h.tapText(tester, 'Discard');
      } finally {
        debugPrint = printer;
        Process.runSync('chmod', ['755', dir.path]);
      }

      expect(shots.every((s) => File(s).existsSync()), isTrue);
      expect(logged, hasLength(2));
      expect(logged, everyElement(contains('(errno 13)')));
      expect(logged, everyElement(isNot(contains(dir.path))));
    });

    testWidgets('back from an editor with photos waiting asks', (tester) async {
      final shots = await shootMany(tester, ['a', 'b']);
      await h.tap(tester, done(2));

      await h.back(tester);
      expect(find.text('Discard 2 photos?'), findsOneWidget);
      await h.tapText(tester, 'Keep');
      expect(find.text('Adjust page 1'), findsOneWidget);

      await h.back(tester);
      await h.tapText(tester, 'Discard');
      expect(find.byType(LibraryScreen), findsOneWidget);
      expect(shots.any((s) => File(s).existsSync()), isFalse);
    });

    testWidgets('back on the last page of many asks about that photo', (
      tester,
    ) async {
      final shots = await shootMany(tester, ['a', 'b']);
      await h.tap(tester, done(2));
      await h.tapText(tester, 'Flatten page');

      await h.back(tester);
      expect(find.text('Discard 1 photo?'), findsOneWidget);
      await h.tapText(tester, 'Keep');
      expect(find.text('Adjust page 2'), findsOneWidget);
      expect(File(shots[1]).existsSync(), isTrue);

      await h.back(tester);
      await h.tapText(tester, 'Discard');
      expect(find.byType(WorkspaceScreen), findsOneWidget);
      expect((await h.store.list()).single.pages, hasLength(1));
      expect(File(shots[1]).existsSync(), isFalse);
    });

    testWidgets('back from one shot in Many pages asks', (tester) async {
      await shootMany(tester, ['a']);
      await h.tap(tester, done(1));

      await h.back(tester);

      expect(find.text('Discard 1 photo?'), findsOneWidget);
      expect(find.text('It is not a page yet.'), findsOneWidget);
    });

    testWidgets('photos shot in Many pages ask even after a switch to One', (
      tester,
    ) async {
      final shots = await shootMany(tester, ['a', 'b']);
      await h.tap(tester, find.text('One page').last);
      await h.tap(tester, done(2));
      await h.tapText(tester, 'Flatten page');

      await h.back(tester);

      expect(find.text('Discard 1 photo?'), findsOneWidget);
      expect(File(shots[1]).existsSync(), isTrue);
    });

    testWidgets('one Many pages shot asks after a switch to One', (
      tester,
    ) async {
      await shootMany(tester, ['a']);
      await h.tap(tester, find.text('One page').last);
      await h.tap(tester, done(1));

      await h.back(tester);

      expect(find.text('Discard 1 photo?'), findsOneWidget);
    });

    testWidgets('a photo imported on the camera in Many pages asks', (
      tester,
    ) async {
      await h.pump(tester);
      final picked = await h.photo(tester, 'picked');
      h.importer.next = () => picked;
      await h.tapText(tester, 'Scan a page');
      await h.tap(tester, find.text('Many pages').last);
      await h.tapLabel(tester, 'Import from gallery');
      await h.tap(tester, done(1));

      await h.back(tester);

      expect(find.text('Discard 1 photo?'), findsOneWidget);
    });

    testWidgets('a One page retake in a Many pages batch still asks', (
      tester,
    ) async {
      final shots = await shootMany(tester, ['a', 'b']);
      await h.nextShot(tester, 'x');
      await h.tap(tester, done(2));
      await h.tapText(tester, 'Retake');
      await h.shoot(tester);
      await h.tapText(tester, 'Flatten page');

      await h.back(tester);

      expect(find.text('Discard 1 photo?'), findsOneWidget);
      expect(File(shots[1]).existsSync(), isTrue);
    });

    testWidgets('a retake shot in Many pages asks', (tester) async {
      await h.pump(tester);
      for (final n in ['a', 'x', 'y']) {
        await h.nextShot(tester, n);
      }
      await h.tapText(tester, 'Scan a page');
      await h.shoot(tester);
      await h.tapText(tester, 'Retake');
      await h.tap(tester, find.text('Many pages').last);
      await h.shoot(tester);
      await h.shoot(tester);
      await h.tap(tester, done(2));
      await h.tapText(tester, 'Flatten page');

      await h.back(tester);

      expect(find.text('Discard 1 photo?'), findsOneWidget);
    });

    testWidgets('a mixed batch asks about 2, then about the last 1', (
      tester,
    ) async {
      final shots = await shootMany(tester, ['a']);
      shots.add(await h.nextShot(tester, 'b'));
      await h.tap(tester, find.text('One page').last);
      await h.shoot(tester);

      await h.back(tester);
      expect(find.text('Discard 2 photos?'), findsOneWidget);
      await h.tapText(tester, 'Keep');
      await h.tapText(tester, 'Flatten page');
      await h.back(tester);
      expect(find.text('Discard 1 photo?'), findsOneWidget);
      await h.tapText(tester, 'Keep');

      expect(find.text('Adjust page 2'), findsOneWidget);
      expect(File(shots[1]).existsSync(), isTrue);
    });

    testWidgets('back from a One page shot leaves without asking', (
      tester,
    ) async {
      await h.pump(tester);
      await h.nextShot(tester, 'a');
      await h.tapText(tester, 'Scan a page');
      await h.shoot(tester);
      expect(find.text('Adjust page 1'), findsOneWidget);

      await h.back(tester);

      expect(find.byType(AlertDialog), findsNothing);
      expect(find.byType(LibraryScreen), findsOneWidget);
    });

    testWidgets('the question fits a narrow phone with large text', (
      tester,
    ) async {
      await tester.runAsync(loadAppFont);
      await shootMany(tester, ['a', 'b']);
      phone(tester, width: 320, textScale: 2);
      tester.view.physicalSize = const Size(320, 568);
      await tester.pumpAndSettle();

      await h.tapLabel(tester, 'Close camera');

      expectWhole(tester, ['Discard 2 photos?', 'Keep', 'Discard']);
      for (final label in ['Keep', 'Discard']) {
        final button = find.ancestor(
          of: find.text(label),
          matching: find.byType(TextButton),
        );
        expect(tester.getSize(button).height, greaterThanOrEqualTo(48));
      }
    });
  });

  group('a workspace action', () {
    late String id;

    setUp(() async => id = (await h.seed('Rent contract', ['a'])).id);

    Future<void> open(WidgetTester tester) async {
      await h.pump(tester);
      await h.tapText(tester, 'Rent contract');
      store().getGate = Completer<void>();
    }

    testWidgets('tapped twice opens one camera', (tester) async {
      await open(tester);
      await h.nextShot(tester, 'shot');

      await tapInList(tester, addTile);
      await tester.pump(const Duration(milliseconds: 30));
      await tester.tap(addTile);
      store().getGate!.complete();
      await tester.pumpAndSettle();

      expect(find.byType(CameraScreen), findsOneWidget);
      expect(h.routes.depth, 3);
    });

    testWidgets('tapped twice opens one review', (tester) async {
      await open(tester);

      await tester.tap(find.text('Review and export').last);
      await tester.pump(const Duration(milliseconds: 30));
      await tester.tap(find.text('Review and export').last);
      store().getGate!.complete();
      await tester.pumpAndSettle();

      expect(find.byType(ReviewExportScreen), findsOneWidget);
      expect(h.routes.depth, 3);
    });

    testWidgets('a read that fails lets the next tap open', (tester) async {
      await open(tester);
      store()
        ..getGate = null
        ..failNextGet(const FileSystemException('read failed'));

      await h.tapText(tester, 'Review and export');
      expect(
        find.text('Could not open this document. Try again.'),
        findsOneWidget,
      );
      await h.dismissMessages(tester);
      await h.tapText(tester, 'Review and export');

      expect(find.byType(ReviewExportScreen), findsOneWidget);
    });

    testWidgets('a read failure is logged without its path', (tester) async {
      await open(tester);
      store()
        ..getGate = null
        ..failNextGet(
          const FileSystemException(
            'x',
            '/some/user/path',
            OSError('Permission denied', 13),
          ),
        );
      final printer = debugPrint;
      final logged = <String?>[];
      try {
        debugPrint = (m, {wrapWidth}) => logged.add(m);
        await h.tapText(tester, 'Review and export');
      } finally {
        debugPrint = printer;
      }

      expect(logged, hasLength(1));
      expect(logged.single, contains('FileSystemException (errno 13)'));
      expect(logged.single, isNot(contains('Permission denied')));
      expect(logged.single, isNot(contains('/some/user/path')));
    });

    testWidgets('on a document deleted meanwhile says it is gone', (
      tester,
    ) async {
      await open(tester);

      await tapInList(tester, addTile);
      await h.store.delete(id);
      store().getGate!.complete();
      await tester.pumpAndSettle();

      expect(find.text('This document is gone.'), findsOneWidget);
      expect(find.byType(CameraScreen), findsNothing);
    });
  });

  group('a page saved after its editor', () {
    testWidgets('was closed drops the photos still waiting', (tester) async {
      final shots = await shootMany(tester, ['a', 'b']);
      await h.tap(tester, done(2));
      h.flattener.gate = Completer<void>();

      await tester.tap(find.text('Flatten page').last);
      await tester.pump();
      h.coordinator.navigatorKey.currentState!.popUntil((r) => r.isFirst);
      h.flattener.gate!.complete();
      await tester.pumpAndSettle();

      expect(find.byType(LibraryScreen), findsOneWidget);
      expect(File(shots[1]).existsSync(), isFalse);
      expect(find.byType(PageEditPage), findsNothing);
    });

    testWidgets('was covered closes the editor, not what covers it', (
      tester,
    ) async {
      await h.seed('Rent contract', ['a']);
      await h.pump(tester);
      await h.tapText(tester, 'Rent contract');
      await h.nextShot(tester, 'shot');
      await tapInList(tester, addTile);
      await tester.pumpAndSettle();
      await h.shoot(tester);
      h.flattener.gate = Completer<void>();

      await tester.tap(find.text('Flatten page').last);
      await tester.pump();
      unawaited(
        h.coordinator.navigatorKey.currentState!.push(
          MaterialPageRoute<void>(builder: (_) => const Text('on top')),
        ),
      );
      await tester.pump();
      h.flattener.gate!.complete();
      await tester.pumpAndSettle();

      expect(find.text('on top'), findsOneWidget);
      expect(find.byType(PageEditPage, skipOffstage: false), findsNothing);
      expect(find.byType(WorkspaceScreen, skipOffstage: false), findsOneWidget);
    });
  });

  testWidgets('import tapped twice picks once', (tester) async {
    await h.pump(tester);
    final photo = photoIn(dir, 'picked');
    await tester.runAsync(() => precache(photo));
    final picking = Completer<void>();
    h.importer
      ..gate = picking
      ..next = () => photo;

    await h.tapText(tester, 'Or import a photo from your gallery');
    await h.tapText(tester, 'Or import a photo from your gallery');
    picking.complete();
    await tester.pumpAndSettle();

    expect(h.importer.calls, 1);
    expect(h.routes.depth, 2);
  });

  group('a pick that ends without a photo lets the next tap open', () {
    for (final (name, first) in [
      ('a failed pick', () => throw const PhotoImportError('denied')),
      ('a cancelled pick', () => null),
    ]) {
      testWidgets(name, (tester) async {
        await h.pump(tester);
        final photo = await h.photo(tester, 'picked');
        var picks = 0;
        h.importer.next = () => picks++ == 0 ? first() : photo;

        await h.tapText(tester, 'Or import a photo from your gallery');
        await h.dismissMessages(tester);
        await h.tapText(tester, 'Or import a photo from your gallery');

        expect(find.byType(OutlineEditorScreen), findsOneWidget);
        expect(h.routes.depth, 2);
      });
    }
  });

  testWidgets('a failed import says so', (tester) async {
    await h.pump(tester);
    h.importer.next = () => throw const PhotoImportError('denied');

    await h.tapText(tester, 'Or import a photo from your gallery');

    expect(find.text('Could not import the photo.'), findsOneWidget);
  });

  testWidgets('a failed import is logged by its code, not its text', (
    tester,
  ) async {
    await h.pump(tester);
    h.importer.next = () => throw const _PathError();
    final logged = <String?>[];
    final printer = debugPrint;
    try {
      debugPrint = (m, {wrapWidth}) => logged.add(m);
      await h.tapText(tester, 'Or import a photo from your gallery');
    } finally {
      debugPrint = printer;
    }

    expect(logged, hasLength(1));
    expect(logged.single, contains('photo_access_denied'));
    expect(logged.single, isNot(contains('/secret')));
  });

  testWidgets('the library shows page previews from its own cache', (
    tester,
  ) async {
    await h.pump(tester);

    final previews = tester
        .widget<LibraryScreen>(find.byType(LibraryScreen))
        .previews!;
    expect(previews.directory.path, '${dir.path}/library-previews');
    expect(previews.flattener, same(h.flattener));
  });

  testWidgets('the app wears the app theme', (tester) async {
    await h.pump(tester);

    final theme = Theme.of(tester.element(find.byType(LibraryScreen)));
    expect(
      theme.scaffoldBackgroundColor,
      AppTheme.light.scaffoldBackgroundColor,
    );
    expect(theme.colorScheme.primary, AppTheme.light.colorScheme.primary);
  });
}

/// An import error whose text holds a path, as a platform message might.
class _PathError extends PhotoImportError {
  const _PathError() : super('photo_access_denied');

  @override
  String toString() => 'PhotoImportError at /secret/pick.jpg';
}
