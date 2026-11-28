import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pagescan/core/document_store.dart';
import 'package:pagescan/core/model/page_size.dart';
import 'package:pagescan/core/model/page_size_choice.dart';
import 'package:pagescan/core/model/scan_document.dart';
import 'package:pagescan/export/document_exporter.dart';
import 'package:pagescan/export/export_exception.dart';
import 'package:pagescan/testing/fakes.dart';
import 'package:pagescan/ui/export/bar_layout.dart';
import 'package:pagescan/ui/export/export_done_screen.dart';
import 'package:pagescan/ui/export/export_flow.dart';
import 'package:pagescan/ui/export/page_size_field.dart';
import 'package:pagescan/ui/export/review_export_screen.dart';
import 'package:pagescan/ui/theme/app_theme.dart';
import 'package:pagescan/ui/widgets/buttons.dart';
import 'package:pagescan/ui/widgets/square_icon_button.dart';

import '../app_font.dart';
import 'export_fakes.dart';

late Directory tmp;
late FakeExport export;
late FakeSharer sharer;
late FakeSaver saver;
late List<ExportDone> done;

ReviewExportScreen screenOf({ScanDocument? document, DocumentStore? store}) =>
    ReviewExportScreen(
      document: document ?? documentOf(3),
      store: store ?? InMemoryDocumentStore(),
      flattener: FakePageFlattener(),
      export: export.call,
      sharer: sharer,
      saver: saver,
      previewDirectory: tmp,
      onBack: () {},
      onDone: done.add,
    );

Future<void> pump(
  WidgetTester tester, {
  ScanDocument? document,
  DocumentStore? store,
  Size screen = const Size(390, 844),
  double textScale = 1,
}) async {
  tester.view.physicalSize = screen;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.light,
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(
          context,
        ).copyWith(textScaler: TextScaler.linear(textScale)),
        child: child!,
      ),
      home: screenOf(document: document, store: store),
    ),
  );
}

/// The store's own copy of a two-page document, as the review screen gets it.
Future<ScanDocument> storedDocument(InMemoryDocumentStore store) async {
  final created = await store.create(name: 'Rent contract');
  return store.save(created.insertPageAfter(-1, documentOf(1).pages.single));
}

/// The whole of [text] fits its box, neither cut nor wrapped onto hidden lines.
void expectWhole(WidgetTester tester, String text) {
  final p = tester.renderObject<RenderParagraph>(find.text(text));
  expect(
    p.getMaxIntrinsicWidth(double.infinity),
    lessThanOrEqualTo(p.size.width + 0.5),
    reason: '"$text" is cut',
  );
}

/// Holds every save open until [release] completes, then fails as for a document it never had.
class SlowStore extends InMemoryDocumentStore {
  final release = Completer<void>();

  @override
  Future<ScanDocument> save(ScanDocument document) async {
    await release.future;
    return super.save(document);
  }
}

class FullDiskStore extends InMemoryDocumentStore {
  @override
  Future<ScanDocument> save(ScanDocument document) =>
      throw const FileSystemException('disk full');
}

VoidCallback? shareButton(WidgetTester tester) =>
    tester.widget<PrimaryButton>(find.byType(PrimaryButton)).onPressed;

Future<void> tapText(WidgetTester tester, String text) async {
  await tester.tap(find.text(text));
  await tester.pumpAndSettle();
}

Future<void> choosePageSize(WidgetTester tester, String option) async {
  await tester.ensureVisible(find.byType(PageSizeField));
  await tester.tap(find.byType(PageSizeField));
  await tester.pumpAndSettle();
  await tapText(tester, option);
}

void main() {
  setUp(() {
    tmp = Directory.systemTemp.createTempSync('review_test');
    final folder = tmp;
    // Registered before any pump, so it runs after the tree is torn down.
    addTearDown(() => folder.deleteSync(recursive: true));
    export = FakeExport();
    sharer = FakeSharer();
    saver = FakeSaver();
    done = [];
  });

  testWidgets('opens on the document name as a PDF of its own page size', (
    tester,
  ) async {
    await pump(tester);

    expect(find.text('Looks good?'), findsOneWidget);
    expect(
      find.text('Swipe through all 3 pages before sending'),
      findsOneWidget,
    );
    expect(find.widgetWithText(TextField, 'Rent contract'), findsOneWidget);
    expect(find.text('.pdf'), findsOneWidget);
    expect(find.text('Auto'), findsOneWidget);
    expect(find.text('Share PDF'), findsOneWidget);
  });

  testWidgets('Images changes the suffix and the share label', (tester) async {
    await pump(tester);

    await tapText(tester, 'Images');

    expect(find.text('.jpg'), findsOneWidget);
    expect(find.text('Share images'), findsOneWidget);
  });

  testWidgets('sharing exports what the user chose and reports done', (
    tester,
  ) async {
    await pump(tester);
    await tester.enterText(find.byType(TextField), 'Bills/2026');
    await tapText(tester, 'Images');

    await tapText(tester, 'Share images');

    expect(
      (export.calls.single.fileName, export.calls.single.format),
      ('Bills/2026', ExportFormat.images),
    );
    expect(sharer.shared, [exported]);
    expect(done.single.fileName, 'Bills_2026');
    expect(done.single.destination, ExportDestination.shared);
  });

  testWidgets('shows progress with controls off, and Cancel stops the export', (
    tester,
  ) async {
    final finish = Completer<ExportedFiles>();
    export.next = (onPage) {
      onPage!(2, 3);
      return finish.future;
    };
    await pump(tester);

    await tester.tap(find.text('Share PDF'));
    await tester.pump();

    expect(find.text('Preparing page 2 of 3'), findsOneWidget);
    expect(shareButton(tester), isNull);
    expect(tester.widget<TextField>(find.byType(TextField)).enabled, isFalse);

    await tester.tap(find.text('Cancel'));
    expect(export.calls.single.cancellation!.isCancelled, isTrue);
    finish.completeError(const ExportCancelledException());
    await tester.pumpAndSettle();

    expect(find.text('Preparing page 2 of 3'), findsNothing);
    expect(shareButton(tester), isNotNull);
    expect(sharer.shared, isEmpty);
  });

  testWidgets('a failure is said in plain words and Try again retries', (
    tester,
  ) async {
    export.next = (_) async => throw PageRenderException(2, 'decoder');
    await pump(tester);

    await tapText(tester, 'Share PDF');
    expect(find.text('Page 2 could not be prepared.'), findsOneWidget);

    export.next = (_) async => exported;
    await tapText(tester, 'Try again');

    expect(export.calls, hasLength(2));
    expect(done, hasLength(1));
    expect(find.text('Page 2 could not be prepared.'), findsNothing);
  });

  testWidgets('a new page size is saved to the document', (tester) async {
    final store = InMemoryDocumentStore();
    final doc = await storedDocument(store);
    await pump(tester, document: doc, store: store);

    await choosePageSize(tester, 'A4');

    expect((await store.get(doc.id))!.pageSize, const FixedPageSize(A4()));
    expect(find.text('A4'), findsOneWidget);
  });

  testWidgets('Save puts the files in Downloads', (tester) async {
    await pump(tester);

    await tapText(tester, 'Save');

    expect(saver.saved, [exported]);
    expect(done.single.destination, ExportDestination.downloads);
  });

  testWidgets('fits a small phone without overflow', (tester) async {
    await pump(tester, screen: const Size(360, 640));

    expect(tester.takeException(), isNull);
    expect(find.text('Share PDF'), findsOneWidget);
  });

  testWidgets('system back does nothing while an export runs', (tester) async {
    export.next = (_) => Completer<ExportedFiles>().future;
    await tester.pumpWidget(
      MaterialApp(theme: AppTheme.light, home: const Text('library')),
    );
    final navigator = tester.state<NavigatorState>(find.byType(Navigator));
    unawaited(navigator.push(MaterialPageRoute(builder: (_) => screenOf())));
    await tester.pumpAndSettle();

    await tapText(tester, 'Share PDF');
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();

    expect(find.byType(ReviewExportScreen), findsOneWidget);
  });

  testWidgets('changing the format or the name clears an old failure', (
    tester,
  ) async {
    export.next = (_) async => throw PageRenderException(2, 'decoder');
    await pump(tester);
    await tapText(tester, 'Share PDF');

    await tapText(tester, 'Images');
    expect(find.text('Page 2 could not be prepared.'), findsNothing);

    await tapText(tester, 'Share images');
    await tester.enterText(find.byType(TextField), 'Bills');
    await tester.pump();
    expect(find.text('Page 2 could not be prepared.'), findsNothing);
  });

  testWidgets('a page size the store cannot write is said in plain words', (
    tester,
  ) async {
    await pump(tester, store: FullDiskStore());

    await choosePageSize(tester, 'A4');

    expect(find.textContaining('Could not save the page size'), findsOneWidget);
  });

  testWidgets('the file name field is named for screen readers', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    await pump(tester);

    expect(
      tester.getSemantics(find.byType(TextField)),
      isSemantics(
        label: 'File name',
        value: 'Rent contract',
        isTextField: true,
      ),
    );
    semantics.dispose();
  });

  group('with the real font', () {
    setUpAll(loadAppFont);

    for (final width in [320.0, 360.0, 393.0, 412.0]) {
      for (final scale in [1.0, 1.15, 1.3, 1.42, 2.0]) {
        testWidgets(
          'at $width px, text scale $scale, every setting reads in full',
          (tester) async {
            for (final (size, label) in [
              (const FixedPageSize(Letter()), 'Letter'),
              (FixedPageSize(CustomPageSize(210, 297)), '210 × 297'),
              (FixedPageSize(CustomPageSize(1000, 1000)), '1000 × 1000'),
            ]) {
              await tester.pumpWidget(const SizedBox());
              await pump(
                tester,
                document: documentOf(3).setPageSize(size),
                screen: Size(width, 640),
                textScale: scale,
              );

              for (final text in ['PDF', 'Images', label]) {
                await tester.ensureVisible(find.text(text));
                final p = tester.renderObject<RenderParagraph>(find.text(text));
                expect(p.didExceedMaxLines, isFalse, reason: '"$text" is cut');
                expectWhole(tester, text);
              }
              expect(tester.takeException(), isNull);
            }
          },
        );
      }
    }

    for (final width in phoneWidths) {
      for (final scale in fineTextScales) {
        testWidgets(
          'at $width px, text scale $scale, Save and Share read in full',
          (tester) async {
            await pump(tester, screen: Size(width, 640), textScale: scale);
            await expectNothingCut(tester, within: find.byType(PrimaryButton));
            await expectNothingCut(tester, within: find.byType(TintButton));

            await tester.ensureVisible(find.text('Images'));
            await tester.tap(find.text('Images'));
            await tester.pump();
            expect(find.text('Share images'), findsOneWidget);
            await expectNothingCut(tester, within: find.byType(PrimaryButton));
          },
        );
      }
    }

    for (final width in phoneWidths) {
      for (final scale in textScales) {
        testWidgets(
          'at $width px, text scale $scale, the file name hint reads in full',
          (tester) async {
            await pump(tester, screen: Size(width, 640), textScale: scale);
            await tester.enterText(find.byType(TextField), '');
            await tester.pump();

            expect(find.text('File name'), findsWidgets);
            await expectNothingCut(tester, within: find.byType(TextField));
          },
        );
      }
    }

    testWidgets('at text scale 0.85 the file name is still a 48 px target', (
      tester,
    ) async {
      await pump(tester, screen: const Size(393, 640), textScale: 0.85);

      expect(
        tester.getSize(find.byType(TextField)).height,
        greaterThanOrEqualTo(48),
      );
      await expectNothingCut(tester);
    });

    testWidgets('a typed name drops the two-line hint height', (tester) async {
      await pump(tester, screen: const Size(320, 640), textScale: 2);
      await tester.enterText(find.byType(TextField), '');
      await tester.pump();
      final empty = tester.getSize(find.byType(TextField)).height;

      await tester.enterText(find.byType(TextField), 'Rent contract');
      await tester.pump();

      expect(tester.getSize(find.byType(TextField)).height, lessThan(empty));
    });

    testWidgets('with the keyboard up the file name stays in view', (
      tester,
    ) async {
      await pump(tester, screen: const Size(320, 640), textScale: 2);

      await tester.showKeyboard(find.byType(TextField));
      tester.view.viewInsets = const FakeViewPadding(bottom: 300);
      await tester.pumpAndSettle();

      final field = tester.getRect(find.byType(TextField));
      expect(field.top, greaterThanOrEqualTo(0));
      expect(field.bottom, lessThanOrEqualTo(640 - 300));
      expect(find.byType(TextField).hitTestable(), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('on a short phone at text scale 2 a failure leaves every '
        'control within reach', (tester) async {
      tester.view.padding = const FakeViewPadding(top: 24, bottom: 48);
      export.next = (_) async => throw const FileSystemException('disk full');
      await pump(tester, screen: const Size(320, 568), textScale: 2);
      shareButton(tester)!();
      await tester.pumpAndSettle();

      expect(find.text('Try again'), findsOneWidget);
      expect(tester.takeException(), isNull);
      for (final control in [
        find.byType(SquareIconButton),
        find.byType(TextField),
        find.text('Images'),
        find.byType(PageSizeField),
        find.byType(TintButton),
        find.byType(PrimaryButton),
        find.text('Try again'),
      ]) {
        await tester.ensureVisible(control);
        await tester.pump();
        expect(control.hitTestable(), findsOneWidget);
        expect(tester.getRect(control).top, greaterThanOrEqualTo(24));
        expect(tester.getRect(control).bottom, lessThanOrEqualTo(568 - 48));
      }
    });

    /// Taps Share at text scale 2 on a [screen] with a 48 px navigation bar and expects each of [shown] whole between the system bars, with no scrolling.
    Future<void> expectShownAfterShare(
      WidgetTester tester,
      Size screen,
      double top,
      List<Finder> shown,
    ) async {
      tester.view.padding = FakeViewPadding(top: top, bottom: 48);
      await pump(tester, screen: screen, textScale: 2);
      await tester.tap(find.byType(PrimaryButton));
      await tester.pumpAndSettle();

      for (final part in shown) {
        final rect = tester.getRect(part);
        expect(part.hitTestable(), findsOneWidget);
        expect(rect.top, greaterThanOrEqualTo(top));
        expect(rect.bottom, lessThanOrEqualTo(screen.height - 48));
      }
    }

    testWidgets('at 360 x 640, text scale 2, a failed Share shows its message '
        'and Try again without scrolling', (tester) async {
      sharer.failure = const FileSystemException('full');

      await expectShownAfterShare(tester, const Size(360, 640), 24, [
        find.textContaining('Could not write the file'),
        find.widgetWithText(TextButton, 'Try again'),
      ]);
    });

    testWidgets('at 320 x 568, text scale 2, a started Share shows its '
        'progress and Cancel without scrolling', (tester) async {
      export.next = (_) => Completer<ExportedFiles>().future;

      await expectShownAfterShare(tester, const Size(320, 568), 48, [
        find.text('Getting ready'),
        find.widgetWithText(TextButton, 'Cancel'),
      ]);
    });

    testWidgets(
      'page progress leaves a reader who scrolled up where they are',
      (tester) async {
        tester.view.padding = const FakeViewPadding(top: 48, bottom: 48);
        void Function(int, int)? page;
        export.next = (onPage) {
          page = onPage;
          return Completer<ExportedFiles>().future;
        };
        await pump(tester, screen: const Size(320, 568), textScale: 2);
        await tester.tap(find.byType(PrimaryButton));
        await tester.pumpAndSettle();
        final outer = tester
            .state<ScrollableState>(
              find
                  .descendant(
                    of: find.byType(PinnedBar),
                    matching: find.byType(Scrollable),
                  )
                  .first,
            )
            .position;
        expect(outer.pixels, greaterThan(0));
        await tester.dragFrom(const Offset(160, 130), const Offset(0, 3000));
        await tester.pumpAndSettle();
        expect(outer.pixels, 0);

        page!(1, 2);
        await tester.pumpAndSettle();

        expect(outer.pixels, 0);
      },
    );
  });

  testWidgets('a failure in the frame the screen leaves does not throw', (
    tester,
  ) async {
    final failing = Completer<ExportedFiles>();
    export.next = (_) => failing.future;
    await pump(tester);
    await tester.tap(find.byType(PrimaryButton));
    await tester.pump();

    failing.completeError(const FileSystemException('full'));
    await tester.idle();
    await tester.pumpWidget(const SizedBox());

    expect(tester.takeException(), isNull);
  });

  testWidgets('a share that throws a plain exception shows the error', (
    tester,
  ) async {
    sharer.failure = Exception('channel gone');
    await pump(tester);

    await tapText(tester, 'Share PDF');

    expect(find.text('Opening the share sheet'), findsNothing);
    expect(
      find.text('Something went wrong while exporting. Try again.'),
      findsOneWidget,
    );
    expect(shareButton(tester), isNotNull);
  });

  testWidgets('while the share sheet is open there is no Cancel', (
    tester,
  ) async {
    sharer.open = Completer<bool>();
    await pump(tester);

    await tapText(tester, 'Share PDF');

    expect(find.text('Opening the share sheet'), findsOneWidget);
    expect(find.text('Cancel'), findsNothing);
    expect(shareButton(tester), isNull);
    sharer.open!.complete(true);
    await tester.pumpAndSettle();
  });

  testWidgets('a page size for a deleted document is said in plain words', (
    tester,
  ) async {
    await pump(tester, store: InMemoryDocumentStore());

    await choosePageSize(tester, 'A4');

    expect(
      find.text(
        'Could not save the page size. This document may have been deleted.',
      ),
      findsOneWidget,
    );
  });

  testWidgets('a new page size clears an old export failure', (tester) async {
    final store = InMemoryDocumentStore();
    export.next = (_) async => throw PageRenderException(2, 'decoder');
    await pump(tester, document: await storedDocument(store), store: store);
    await tapText(tester, 'Share PDF');
    expect(find.text('Page 2 could not be prepared.'), findsOneWidget);

    await choosePageSize(tester, 'A4');

    expect(find.text('Page 2 could not be prepared.'), findsNothing);
  });

  testWidgets('Share waits for a page size that is still being saved', (
    tester,
  ) async {
    final store = SlowStore();
    await pump(tester, store: store);

    await choosePageSize(tester, 'A4');

    expect(shareButton(tester), isNull);
    store.release.complete();
    await tester.pumpAndSettle();
  });

  testWidgets('progress is announced to screen readers', (tester) async {
    final semantics = tester.ensureSemantics();
    export.next = (onPage) {
      onPage!(2, 3);
      return Completer<ExportedFiles>().future;
    };
    await pump(tester);

    await tester.tap(find.text('Share PDF'));
    await tester.pump();

    expect(
      tester.getSemantics(find.text('Preparing page 2 of 3')),
      isSemantics(label: 'Preparing page 2 of 3', isLiveRegion: true),
    );
    semantics.dispose();
  });
}
