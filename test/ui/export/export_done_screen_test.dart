import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pagescan/export/document_exporter.dart';
import 'package:pagescan/ui/export/export_done_screen.dart';
import 'package:pagescan/ui/theme/app_theme.dart';

import '../app_font.dart';

const pdf = (format: ExportFormat.pdf, paths: ['/x/Rent.pdf'], pageCount: 5);
const images = (
  format: ExportFormat.images,
  paths: ['/x/Rent-1.jpg', '/x/Rent-2.jpg'],
  pageCount: 2,
);

Future<List<String>> pump(
  WidgetTester tester, {
  ExportedFiles files = pdf,
  ExportDestination destination = ExportDestination.shared,
  double textScale = 1,
  String fileName = 'Rent contract',
}) async {
  final taps = <String>[];
  await tester.pumpWidget(
    MaterialApp(
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(
          context,
        ).copyWith(textScaler: TextScaler.linear(textScale)),
        child: child!,
      ),
      theme: AppTheme.light,
      home: ExportDoneScreen(
        files: files,
        fileName: fileName,
        destination: destination,
        onShareAgain: () => taps.add('share again'),
        onScanAnother: () => taps.add('scan'),
        onBackToScans: () => taps.add('library'),
      ),
    ),
  );
  return taps;
}

void main() {
  testWidgets('after sharing a PDF it says so and sums up the file', (
    tester,
  ) async {
    await pump(tester);

    expect(find.text('Shared, crisp and flat'), findsOneWidget);
    expect(
      find.text(
        'Your document is saved here too, so you can share it again any time.',
      ),
      findsOneWidget,
    );
    expect(find.text('Rent contract.pdf'), findsOneWidget);
    expect(find.text('5 pages · one PDF'), findsOneWidget);
  });

  testWidgets('after saving images it points to Downloads', (tester) async {
    await pump(tester, files: images, destination: ExportDestination.downloads);

    expect(find.text('Saved to Downloads'), findsOneWidget);
    expect(find.textContaining('Downloads folder'), findsOneWidget);
    expect(find.text('Rent contract'), findsOneWidget);
    expect(find.text('2 images'), findsOneWidget);
  });

  testWidgets('one page is singular', (tester) async {
    await pump(
      tester,
      files: (format: ExportFormat.pdf, paths: ['/x/a.pdf'], pageCount: 1),
    );

    expect(find.text('1 page · one PDF'), findsOneWidget);
  });

  testWidgets('each button calls its own callback', (tester) async {
    final taps = await pump(tester);

    await tester.ensureVisible(find.text('Share again'));
    await tester.tap(find.text('Share again'));
    await tester.tap(find.text('Scan something else'));
    await tester.tap(find.text('Back to your scans'));

    expect(taps, ['share again', 'scan', 'library']);
  });

  testWidgets('fits a small phone without overflow', (tester) async {
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await pump(tester);

    expect(tester.takeException(), isNull);
  });

  group('with the real font', () {
    setUpAll(loadAppFont);

    Future<void> phone(
      WidgetTester tester,
      double width, {
      double textScale = 1,
      ExportDestination destination = ExportDestination.shared,
      String fileName = 'Rent contract',
    }) async {
      tester.view.physicalSize = Size(width, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await pump(
        tester,
        textScale: textScale,
        destination: destination,
        fileName: fileName,
      );
    }

    testWidgets('a 60 character name reads in full', (tester) async {
      const name =
          'Rent contract for the flat on Baker Street signed March 2026';
      await phone(tester, 360, fileName: name);

      await expectNothingCut(tester, within: find.text('$name.pdf'));
    });

    testWidgets('at 320 px, text scale 2, no headline word is broken', (
      tester,
    ) async {
      await phone(
        tester,
        320,
        textScale: 2,
        destination: ExportDestination.downloads,
      );

      final headline = find.text('Saved to Downloads');
      await expectNothingCut(tester, within: headline);
      expect(
        tester.renderObject<RenderParagraph>(headline).text.style!.fontSize,
        greaterThanOrEqualTo(24.9),
      );
    });

    void expectOneLine(WidgetTester tester, String text) {
      final p = tester.renderObject<RenderParagraph>(find.text(text));
      expect(p.didExceedMaxLines, isFalse, reason: '"$text" is cut');
      expect(
        p.getMaxIntrinsicWidth(double.infinity),
        lessThanOrEqualTo(p.size.width + 0.5),
        reason: '"$text" wraps',
      );
    }

    for (final width in phoneWidths) {
      for (final scale in fineTextScales) {
        testWidgets(
          'at $width px, text scale $scale, the name and buttons read in full',
          (tester) async {
            await phone(tester, width, textScale: scale);
            await expectNothingCut(tester);
          },
        );
      }
    }

    for (final width in [320.0, 360.0, 412.0]) {
      testWidgets('at $width px, text scale 2, the name keeps half the card', (
        tester,
      ) async {
        await phone(tester, width, textScale: 2);

        final name = find.text('Rent contract.pdf');
        final card = find.ancestor(
          of: name,
          matching: find.byType(DecoratedBox),
        );
        expect(
          tester.getSize(name).width,
          greaterThanOrEqualTo(tester.getSize(card.first).width / 2),
        );
        await expectNothingCut(tester, within: find.text('Back to your scans'));
        await expectNothingCut(tester, within: find.text('Share again'));
        expect(tester.takeException(), isNull);
      });
    }

    for (final (width, scale) in [
      (320.0, 1.0),
      (360.0, 1.0),
      (360.0, 1.3),
      (393.0, 1.15),
      (393.0, 1.2),
      (412.0, 1.0),
      (412.0, 1.3),
    ]) {
      testWidgets('at $width px, text scale $scale, name and detail fit', (
        tester,
      ) async {
        await phone(tester, width, textScale: scale);

        expectOneLine(tester, 'Rent contract.pdf');
        expectOneLine(tester, '5 pages · one PDF');
      });
    }
  });

  testWidgets('the headline is a heading and the glow matches the mockup', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    await pump(tester);

    expect(
      tester.getSemantics(find.text('Shared, crisp and flat')),
      isSemantics(isHeader: true),
    );
    expect(
      tester.widget<ImageFiltered>(find.byType(ImageFiltered)).imageFilter,
      ImageFilter.blur(sigmaX: 32, sigmaY: 32),
    );
    semantics.dispose();
  });
}
