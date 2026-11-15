import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pagescan/core/model/doc_page.dart';
import 'package:pagescan/core/model/scan_filter.dart';
import 'package:pagescan/ui/workspace/page_grid.dart';
import 'package:pagescan/ui/workspace/preview_cache.dart';

import '../widgets/host.dart';
import '../app_font.dart';
import 'fakes.dart';
import 'finders.dart';

void main() {
  late Directory dir;
  late WritingFlattener flattener;
  PreviewCache? cache;
  late List<String> taps;

  setUp(() {
    dir = Directory.systemTemp.createTempSync('page_grid_test');
    flattener = WritingFlattener();
    cache = null;
    taps = [];
  });

  tearDown(() => dir.deleteSync(recursive: true));

  /// Made inside each test, so its futures run on the test's fake clock.
  PreviewCache previews() => cache ??= PreviewCache(
    flattener: flattener,
    directory: Directory('${dir.path}/previews'),
  );

  Future<void> pumpGrid(
    WidgetTester tester,
    List<DocPage> pages, {
    String? selectedId,
    double width = 358,
  }) async {
    await tester.pumpWidget(
      host(
        SizedBox(
          width: width,
          child: PageGrid(
            pages: pages,
            selectedId: selectedId,
            previews: previews(),
            onTap: (id) => taps.add(id),
            onAdd: () => taps.add('add'),
            onMove: (id, before) => taps.add('move $id before $before'),
          ),
        ),
      ),
    );
    await tester.pump();
  }

  testWidgets('numbers the pages, labels the selected one and taps through', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    final pages = [realPage(dir, 'a'), realPage(dir, 'b')];
    await pumpGrid(tester, pages, selectedId: 'b');

    expect(find.text('1'), findsOneWidget);
    expect(find.text('2 selected'), findsOneWidget);
    expect(find.text('Add page'), findsOneWidget);
    expect(
      find.bySemanticsLabel('Add a page after the selected one'),
      findsOneWidget,
    );

    await tester.tap(tile('a'));
    await tester.tap(addTile);
    expect(taps, ['a', 'add']);
    semantics.dispose();
  });

  testWidgets(
    'shows the flat page turned until the filtered preview is ready',
    (tester) async {
      flattener.gate = Completer<void>();
      final page = realPage(
        dir,
        'a',
        filter: ScanFilter.grayscale,
        quarterTurns: 1,
      );
      await pumpGrid(tester, [page]);

      expect(shownPath(tester, 'a'), page.flatPath);
      final turned = find.descendant(
        of: tile('a'),
        matching: find.byType(RotatedBox),
      );
      expect(tester.widget<RotatedBox>(turned).quarterTurns, 1);

      flattener.gate!.complete();
      await tester.pump();
      await tester.pump();

      expect(tester.widget<RotatedBox>(turned).quarterTurns, 0);
      expect(shownPath(tester, 'a'), previews().cached(page)!.path);
      expect(flattener.renders.single.filter, ScanFilter.grayscale);
    },
  );

  testWidgets('a filter change never shows the previous preview', (
    tester,
  ) async {
    final page = realPage(dir, 'a');
    await pumpGrid(tester, [page]);
    final before = previews().cached(page)!.path;
    flattener.gate = Completer<void>();

    final enhanced = page.copyWith(filter: ScanFilter.enhance);
    await pumpGrid(tester, [enhanced]);

    expect(shownPath(tester, 'a'), page.flatPath);
    flattener.gate!.complete();
    await tester.pump();
    await tester.pump();
    expect(shownPath(tester, 'a'), previews().cached(enhanced)!.path);
    expect(shownPath(tester, 'a'), isNot(before));
  });

  testWidgets(
    'a filter and turn change keep the shown picture until the next one is decoded',
    (tester) async {
      final page = realPage(dir, 'a');
      await pumpGrid(tester, [page]);
      final image = find.descendant(
        of: tile('a'),
        matching: find.byType(Image),
      );
      final shown = tester.state(image);
      flattener.gate = Completer<void>();

      final turned = page.copyWith(filter: ScanFilter.enhance, quarterTurns: 1);
      await pumpGrid(tester, [turned]);
      expect(shownPath(tester, 'a'), page.flatPath);
      expect(tester.state(image), same(shown));

      flattener.gate!.complete();
      await tester.pump();
      await tester.pump();
      expect(shownPath(tester, 'a'), previews().cached(turned)!.path);
      expect(tester.state(image), same(shown));
      expect(tester.widget<Image>(image).gaplessPlayback, isTrue);
    },
  );

  testWidgets(
    'turning a page that is already turned never shows its old preview turned again',
    (tester) async {
      imageCache.clear();
      imageCache.clearLiveImages();
      final page = realPage(dir, 'a', quarterTurns: 1);
      final tileImage = find.descendant(
        of: tile('a'),
        matching: find.byType(RawImage),
      );
      final box = find.descendant(
        of: tile('a'),
        matching: find.byType(RotatedBox),
      );
      Future<void> frame() async {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 30)),
        );
        await tester.pump();
      }

      await tester.runAsync(() => previews().render(page));
      await pumpGrid(tester, [page]);
      for (var i = 0; i < 20; i++) {
        await frame();
      }
      expect(tester.widget<RawImage>(tileImage).image!.width, 6);
      expect(flattener.renders, hasLength(1));
      flattener.gate = Completer<void>();

      await pumpGrid(tester, [page.copyWith(quarterTurns: 2)]);
      for (var i = 0; i < 20; i++) {
        await frame();
        final picture = tester.widget<RawImage>(tileImage).image!;
        final oldPreviewTurned =
            picture.width == 6 &&
            tester.widget<RotatedBox>(box).quarterTurns != 0;
        expect(oldPreviewTurned, isFalse, reason: 'frame $i');
      }
    },
  );

  testWidgets(
    'a page whose flat file is gone shows that its preview is unavailable',
    (tester) async {
      final semantics = tester.ensureSemantics();
      final page = realPage(dir, 'a');
      File(page.flatPath).deleteSync();

      await pumpGrid(tester, [page]);

      expect(find.byIcon(Icons.broken_image_outlined), findsOneWidget);
      expect(tester.takeException(), isA<FileSystemException>());
      semantics.dispose();
    },
  );

  testWidgets(
    'a selected page is one semantics node with its label and state',
    (tester) async {
      final semantics = tester.ensureSemantics();
      await pumpGrid(tester, [realPage(dir, 'a')], selectedId: 'a');

      expect(
        tester.getSemantics(tile('a')),
        isSemantics(
          label: 'Page 1',
          isButton: true,
          isSelected: true,
          children: <Matcher>[],
        ),
      );
      semantics.dispose();
    },
  );

  testWidgets('a new flat file (corners redone, retaken) refreshes the tile', (
    tester,
  ) async {
    final page = realPage(dir, 'a', filter: ScanFilter.grayscale);
    await pumpGrid(tester, [page]);
    await tester.pump();
    final retaken = page.copyWith(flatPath: '${dir.path}/flat/a2.jpg');
    writePng(retaken.flatPath);
    File(
      retaken.flatPath,
    ).setLastModifiedSync(File(page.flatPath).lastModifiedSync());

    await pumpGrid(tester, [retaken]);
    await tester.pump();
    await tester.pump();

    expect(shownPath(tester, 'a'), previews().cached(retaken)!.path);
    expect(flattener.renders.last.flatPath, retaken.flatPath);
  });

  testWidgets('a slow earlier render never replaces the newer preview', (
    tester,
  ) async {
    final gray = realPage(dir, 'a', filter: ScanFilter.grayscale);
    await pumpGrid(tester, [gray]);
    await tester.pump();
    final shown = previews().cached(gray)!.path;
    flattener.gate = Completer<void>();

    await pumpGrid(tester, [gray.copyWith(filter: ScanFilter.enhance)]);
    await pumpGrid(tester, [gray]);
    expect(shownPath(tester, 'a'), shown);
    flattener.gate!.complete();
    await tester.pump();
    await tester.pump();

    expect(shownPath(tester, 'a'), shown);
  });

  testWidgets('captions show in full at large text on a 320 wide phone', (
    tester,
  ) async {
    await loadAppFont();
    phone(tester, width: 320, textScale: 2);
    final pages = [
      for (final id in ['a', 'b', 'c']) realPage(dir, id),
    ];
    await pumpGrid(tester, pages, selectedId: 'c', width: 288);

    expect(tester.takeException(), isNull);
    expectWhole(tester, ['1', '2', '3 selected', 'Add page']);
  });

  group('with the real font', () {
    setUpAll(loadAppFont);

    for (final (width, scale) in [(393.0, 1.55), (412.0, 2.0)]) {
      testWidgets('at $width px, text scale $scale, three cells share a row', (
        tester,
      ) async {
        phone(tester, width: width, textScale: scale);
        final pages = [
          for (final id in ['a', 'b']) realPage(dir, id),
        ];
        await pumpGrid(tester, pages, width: width - 32);

        final top = tester.getTopLeft(tile('a')).dy;
        expect(tester.getTopLeft(tile('b')).dy, top);
        expect(
          tester.getTopRight(tile('b')).dx,
          lessThan(tester.getTopLeft(find.text('Add page')).dx),
        );
      });
    }

    for (final width in phoneWidths) {
      for (final scale in fineTextScales) {
        testWidgets('at $width px, text scale $scale, the grid reads in full', (
          tester,
        ) async {
          phone(tester, width: width, textScale: scale);
          final pages = [
            for (final id in ['a', 'b']) realPage(dir, id),
          ];
          await pumpGrid(tester, pages, selectedId: 'b', width: width - 32);

          await expectNothingCut(tester);
          if (scale == 1 && width >= 360) {
            final y = tester.getTopLeft(tile('a')).dy;
            expect(tester.getTopLeft(find.text('Add page')).dy, greaterThan(y));
            expect(
              tester.getTopRight(tile('b')).dx,
              lessThan(tester.getTopLeft(find.text('Add page')).dx),
            );
          }
        });
      }
    }
  });
}
