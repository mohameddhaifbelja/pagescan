import 'dart:io';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pagescan/core/model/doc_page.dart';
import 'package:pagescan/ui/theme/app_theme.dart';
import 'package:pagescan/ui/widgets/paper_thumbnail.dart';
import 'package:pagescan/ui/workspace/page_grid.dart';
import 'package:pagescan/ui/workspace/page_list.dart';
import 'package:pagescan/ui/workspace/preview_cache.dart';

import 'fakes.dart';
import 'finders.dart';

void main() {
  late Directory dir;
  late List<String> taps;
  PreviewCache? cache;

  setUp(() {
    dir = Directory.systemTemp.createTempSync('page_list_test');
    taps = [];
    cache = null;
  });

  tearDown(() => dir.deleteSync(recursive: true));

  /// Shows [pages] in a list on a [width] by [height] screen at [density].
  Future<void> pumpList(
    WidgetTester tester,
    List<DocPage> pages, {
    double width = 390,
    double height = 844,
    double density = 1,
    String? selectedId,
  }) async {
    tester.view
      ..devicePixelRatio = density
      ..physicalSize = Size(width, height) * density;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: Scaffold(
          body: PageList(
            header: const SizedBox(height: 100, child: Text('header')),
            pages: pages,
            selectedId: selectedId,
            previews: cache ??= PreviewCache(
              flattener: WritingFlattener(),
              directory: Directory('${dir.path}/previews'),
            ),
            onTap: taps.add,
            onTapOutside: () => taps.add('outside'),
            onDoubleTap: (id) => taps.add('zoom $id'),
            footer: TextButton(
              onPressed: () => taps.add('footer'),
              child: const Text('Add page'),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
  }

  List<DocPage> pagesOf(List<String> ids) => [
    for (final id in ids) realPage(dir, id),
  ];

  /// Page [id], built but maybe off screen.
  Finder built(String id) =>
      find.byKey(ValueKey('page-$id'), skipOffstage: false);

  testWidgets('pages show one below the other, in order, nearly screen wide', (
    tester,
  ) async {
    await pumpList(tester, pagesOf(['a', 'b', 'c']));

    expect(tester.getSize(tile('a')).width, greaterThanOrEqualTo(0.8 * 390));
    expect(
      tester.getTopLeft(built('b')).dy,
      tester.getBottomLeft(tile('a')).dy + 16,
    );
    expect(find.text('1 / 3'), findsOneWidget);
    await tester.drag(pageScroll.first, const Offset(0, -900));
    await tester.pump(kDoubleTapTimeout);
    expect(
      tester.getTopLeft(tile('c')).dy,
      tester.getBottomLeft(tile('b')).dy + 16,
    );
    expect(find.text('3 / 3'), findsOneWidget);
  });

  testWidgets('a 30-page document builds only the pages near the screen', (
    tester,
  ) async {
    await pumpList(tester, pagesOf([for (var i = 0; i < 30; i++) 'p$i']));

    final previews = find.byType(PagePreview, skipOffstage: false);
    expect(previews.evaluate().length, inInclusiveRange(1, 3));

    await tester.drag(pageScroll.first, const Offset(0, -6000));
    await tester.pump(kDoubleTapTimeout);
    expect(previews.evaluate().length, inInclusiveRange(1, 4));
    expect(built('p0'), findsNothing);
  });

  testWidgets('on a wide screen a page is 600 wide and centred', (
    tester,
  ) async {
    await pumpList(tester, pagesOf(['a']), width: 1000, height: 800);

    expect(tester.getSize(tile('a')).width, 600);
    expect(tester.getCenter(tile('a')).dx, 500);
  });

  testWidgets('a page decodes at its width on screen in pixels', (
    tester,
  ) async {
    await pumpList(tester, pagesOf(['a']), width: 400, density: 3);

    final image = tester.widget<Image>(
      find.descendant(of: tile('a'), matching: find.byType(Image)),
    );
    const picture = 400 - 2 * 16 - 2 * 8;
    expect((image.image as ResizeImage).width, picture * 3);
  });

  testWidgets('a page takes its own aspect and a turn swaps it in place', (
    tester,
  ) async {
    final pages = pagesOf(['a', 'b']);
    await pumpList(tester, pages);
    const picture = 390 - 2 * 16 - 2 * 8;
    expect(tester.getSize(tile('a')).height, picture * 6 / 4 + 16);

    await pumpList(tester, [pages[0].copyWith(quarterTurns: 1), pages[1]]);

    expect(
      tester.getSize(tile('a')).height,
      closeTo(picture * 4 / 6 + 16, .01),
    );
    expect(
      tester.getTopLeft(tile('b')).dy,
      tester.getBottomLeft(tile('a')).dy + 16,
    );
  });

  testWidgets('a page whose image cannot be read takes the A4 shape', (
    tester,
  ) async {
    final page = realPage(dir, 'a');
    File(page.flatPath).deleteSync();
    await pumpList(tester, [page]);
    tester.takeException();

    final size = tester.getSize(tile('a'));
    expect(size.height - 16, closeTo((size.width - 16) * 1.41421, .01));
  });

  testWidgets('taps reach the page, the gutter beside it and the footer', (
    tester,
  ) async {
    await pumpList(tester, pagesOf(['a']), selectedId: 'a');

    await tester.tap(tile('a'));
    await tester.pump(kDoubleTapTimeout);
    await tester.tapAt(tester.getTopLeft(tile('a')) + const Offset(-8, 40));
    await tester.tap(find.text('Add page'));

    expect(taps, ['a', 'outside', 'footer']);
    final ring = find.descendant(
      of: tile('a'),
      matching: find.byType(PaperThumbnail),
    );
    expect(tester.widget<PaperThumbnail>(ring).selected, isTrue);
  });
}
