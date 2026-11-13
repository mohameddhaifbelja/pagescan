import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pagescan/ui/library/document_tiles.dart';
import 'package:pagescan/ui/library/library_bottom_bar.dart';
import 'package:pagescan/ui/theme/tokens.dart';

import '../widgets/host.dart';
import 'seed.dart';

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
}
