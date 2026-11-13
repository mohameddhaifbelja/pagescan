import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pagescan/ui/library/document_tiles.dart';
import 'package:pagescan/ui/library/library_bottom_bar.dart';
import 'package:pagescan/ui/theme/tokens.dart';

import '../widgets/host.dart';
import 'library_host.dart';

void main() {
  setUpAll(
    () =>
        (FontLoader(AppType.fontFamily)
              ..addFont(
                rootBundle.load('assets/fonts/PlusJakartaSans-Medium.ttf'),
              )
              ..addFont(
                rootBundle.load('assets/fonts/PlusJakartaSans-Bold.ttf'),
              ))
            .load(),
  );

  for (final (width, scale) in [
    (320.0, 1.0),
    (360.0, 1.0),
    (412.0, 1.0),
    (412.0, 1.3),
    (412.0, 1.5),
  ]) {
    testWidgets('card and bottom bar text fit at $width px, scale $scale', (
      tester,
    ) async {
      tester.view.physicalSize =
          Size(width, 844) * tester.view.devicePixelRatio;
      addTearDown(tester.view.reset);
      final rent = await Shelf().seed(
        'Rent contract',
        pages: 5,
        finished: false,
      );
      await tester.pumpWidget(
        host(
          MediaQuery.withClampedTextScaling(
            minScaleFactor: scale,
            maxScaleFactor: scale,
            child: SingleChildScrollView(
              child: Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.all(AppSpace.s24),
                    child: ContinueCard(
                      document: rent,
                      now: now,
                      onOpen: (_) {},
                      onActions: (_) {},
                    ),
                  ),
                  LibraryBottomBar(onScan: () {}, onImport: () {}),
                ],
              ),
            ),
          ),
        ),
      );
      expect(tester.takeException(), isNull);
      for (final text in [
        'Scan a page',
        'Import',
        'Continue your draft',
        'Rent contract',
      ]) {
        final paragraph = tester.renderObject<RenderParagraph>(find.text(text));
        expect(paragraph.didExceedMaxLines, isFalse, reason: text);
      }
    });
  }

  for (final width in [320.0, 360.0, 393.0, 412.0]) {
    for (final scale in [1.0, 1.15, 1.3, 1.5, 2.0]) {
      testWidgets('grid names, captions and count fit at $width px, '
          'scale $scale', (tester) async {
        tester.view.physicalSize =
            Size(width, 844) * tester.view.devicePixelRatio;
        addTearDown(tester.view.reset);
        final shelf = Shelf();
        final documents = [
          await shelf.seed('Car insurance', pages: 3, daysAgo: 4),
          await shelf.seed('Lecture notes', pages: 12, daysAgo: 11),
          await shelf.seed('Pharmacy receipt', daysAgo: 400),
        ];
        await tester.pumpWidget(
          host(
            MediaQuery.withClampedTextScaling(
              minScaleFactor: scale,
              maxScaleFactor: scale,
              child: CustomScrollView(
                slivers: [
                  const SliverPadding(
                    padding: EdgeInsets.all(AppSpace.s24),
                    sliver: SliverToBoxAdapter(
                      child: SectionHeader(title: 'Recent', count: 3),
                    ),
                  ),
                  SliverPadding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSpace.s24,
                    ),
                    sliver: DocumentGrid(
                      documents: documents,
                      now: now,
                      onOpen: (_) {},
                      onActions: (_) {},
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
        expect(tester.takeException(), isNull);
        final accepted = width == 320 && scale == 2.0;
        final texts = [
          '3 documents',
          for (final d in documents)
            if (!(accepted && d.name == 'Car insurance')) d.name,
        ];
        final captions = find.textContaining(' · ');
        for (final text in texts) {
          final paragraph = tester.renderObject<RenderParagraph>(
            find.text(text),
          );
          expect(paragraph.didExceedMaxLines, isFalse, reason: text);
        }
        expect(captions, findsNWidgets(3));
        for (final caption in tester.renderObjectList<RenderParagraph>(
          captions,
        )) {
          expect(
            caption.didExceedMaxLines,
            isFalse,
            reason: caption.text.toPlainText(),
          );
        }
      });
    }
  }

  for (final (width, height) in [(320.0, 568.0), (360.0, 640.0)]) {
    testWidgets('at $width x $height, scale 2.0, the header scrolls away '
        'with the results', (tester) async {
      final shelf = Shelf();
      for (var i = 0; i < 9; i++) {
        await shelf.seed('Doc $i', daysAgo: i);
      }
      await pumpLibrary(
        tester,
        shelf.store,
        width: width,
        height: height,
        textScale: 2,
      );
      expect(tester.takeException(), isNull);
      expect(find.text('Scan a page').hitTestable(), findsOneWidget);
      final results = find
          .descendant(
            of: find.byType(CustomScrollView),
            matching: find.byType(Scrollable),
          )
          .first;
      await tester.scrollUntilVisible(
        find.text('Doc 8'),
        200,
        scrollable: results,
      );
      expect(tester.takeException(), isNull);
      expect(find.text('Your scans').hitTestable(), findsNothing);
      expect(find.text('Scan a page').hitTestable(), findsOneWidget);
    });
  }

  testWidgets('at 412 x 915, scale 1.0, the header sits where it did', (
    tester,
  ) async {
    final shelf = Shelf();
    await shelf.seed('Taxes', daysAgo: 1);
    await pumpLibrary(tester, shelf.store, width: 412, height: 915);
    expect(tester.takeException(), isNull);
    expect(tester.getTopLeft(find.text('Your scans')).dy, 36);
    expect(tester.getTopLeft(find.byType(TextField)).dy, lessThan(160));
  });

  for (final width in [320.0, 360.0, 393.0, 412.0]) {
    for (final scale in [1.0, 2.0]) {
      testWidgets(
        'the empty library fits the keyboard at ${width}x568, scale $scale',
        (tester) async {
          tester.view.viewInsets = FakeViewPadding(
            bottom: 300 * tester.view.devicePixelRatio,
          );
          addTearDown(tester.view.resetViewInsets);
          await pumpLibrary(
            tester,
            Shelf().store,
            width: width,
            height: 568,
            textScale: scale,
          );
          expect(tester.takeException(), isNull);
          expect(find.text('Scan a page'), findsOneWidget);
          expect(
            find.text('Or import a photo from your gallery'),
            findsOneWidget,
          );
          final paragraphs = tester.renderObjectList<RenderParagraph>(
            find.byType(RichText),
          );
          for (final paragraph in paragraphs) {
            expect(
              paragraph.didExceedMaxLines,
              isFalse,
              reason: paragraph.text.toPlainText(),
            );
          }
        },
      );
    }
  }
}
