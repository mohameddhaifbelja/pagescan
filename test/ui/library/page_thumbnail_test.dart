import 'dart:async';
import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pagescan/core/model/corners.dart';
import 'package:pagescan/core/model/doc_page.dart';
import 'package:pagescan/core/model/page_outline.dart';
import 'package:pagescan/core/model/scan_filter.dart';
import 'package:pagescan/ui/library/page_thumbnail.dart';
import 'package:pagescan/ui/workspace/preview_cache.dart';

import '../widgets/host.dart';
import '../workspace/fakes.dart' show WritingFlattener;
import 'images.dart';

DocPage pageAt(
  String path, {
  int quarterTurns = 0,
  ScanFilter filter = ScanFilter.original,
}) => DocPage(
  id: 'p',
  originalPath: null,
  flatPath: path,
  outline: PageOutline(Corners.inset()),
  quarterTurns: quarterTurns,
  filter: filter,
);

Future<void> pumpThumbnail(
  WidgetTester tester,
  DocPage? page, {
  PreviewCache? previews,
}) async {
  await pumpWithImages(
    tester,
    host(
      SizedBox(
        width: 100,
        height: 120,
        child: PageThumbnail(page: page, previews: previews),
      ),
    ),
  );
}

String shownPath(WidgetTester tester) {
  final image = tester.widget<Image>(find.byType(Image)).image as ResizeImage;
  return (image.imageProvider as FileImage).file.path;
}

void main() {
  late Directory dir;

  setUpAll(() => dir = Directory.systemTemp.createTempSync('thumbs'));
  tearDownAll(() => dir.deleteSync(recursive: true));

  Size shownSize(WidgetTester tester) => tester.getSize(find.byType(RawImage));

  testWidgets('a document without pages shows the paper placeholder', (
    tester,
  ) async {
    await pumpThumbnail(tester, null);
    expect(find.byType(PaperPlaceholder), findsOneWidget);
    expect(find.byType(Image), findsNothing);
  });

  testWidgets('a missing file shows the placeholder, not an error', (
    tester,
  ) async {
    await pumpThumbnail(tester, pageAt('${dir.path}/gone.png'));
    expect(find.byType(PaperPlaceholder), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a large page decodes at thumbnail size, not full size', (
    tester,
  ) async {
    await pumpThumbnail(tester, pageAt(writePng(dir, 1200, 1600)));
    final decoded = tester.widget<RawImage>(find.byType(RawImage)).image!;
    final dpr = tester.view.devicePixelRatio;
    expect(decoded.width, lessThanOrEqualTo(100 * dpr));
    expect(decoded.height, lessThanOrEqualTo(120 * dpr));
    expect(shownSize(tester), const Size(90, 120));
  });

  testWidgets('a receipt stays tall and narrow', (tester) async {
    await pumpThumbnail(tester, pageAt(writePng(dir, 400, 1600)));
    expect(shownSize(tester), const Size(30, 120));
  });

  testWidgets('a landscape page stays wide', (tester) async {
    await pumpThumbnail(tester, pageAt(writePng(dir, 1600, 1200)));
    expect(shownSize(tester), const Size(100, 75));
  });

  testWidgets('a quarter-turned landscape page shows upright and tall', (
    tester,
  ) async {
    await pumpThumbnail(
      tester,
      pageAt(writePng(dir, 1600, 1200), quarterTurns: 1),
    );
    expect(tester.getSize(find.byType(RotatedBox)), const Size(90, 120));
  });

  testWidgets(
    'with previews, a filtered turned page shows its rendered preview',
    (tester) async {
      final flattener = WritingFlattener();
      final previews = PreviewCache(
        flattener: flattener,
        directory: Directory('${dir.path}/previews'),
      );
      final page = pageAt(
        writePng(dir, 400, 600),
        quarterTurns: 1,
        filter: ScanFilter.blackWhite,
      );
      await pumpThumbnail(tester, page, previews: previews);
      final preview = await tester.runAsync(() => previews.render(page));
      await tester.pump();

      expect(shownPath(tester), preview!.path);
      expect(flattener.renders.single.filter, ScanFilter.blackWhite);
      expect(flattener.renders.single.quarterTurns, 1);
      expect(
        tester.widget<RotatedBox>(find.byType(RotatedBox)).quarterTurns,
        0,
      );
    },
  );

  testWidgets('with previews, a missing flat page shows the placeholder', (
    tester,
  ) async {
    final previews = PreviewCache(
      flattener: WritingFlattener(),
      directory: Directory('${dir.path}/previews'),
    );
    await pumpThumbnail(
      tester,
      pageAt('${dir.path}/gone.png', filter: ScanFilter.grayscale),
      previews: previews,
    );
    await tester.pump();
    expect(find.byType(PaperPlaceholder), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  for (final (label, first, second, shown) in [
    (
      'a filter change',
      (filter: ScanFilter.grayscale, turns: 0),
      (filter: ScanFilter.blackWhite, turns: 0),
      '_blackWhite_0_',
    ),
    (
      'a turn change',
      (filter: ScanFilter.grayscale, turns: 1),
      (filter: ScanFilter.grayscale, turns: 2),
      '_grayscale_2_',
    ),
  ]) {
    testWidgets('$label during a render shows the new preview', (tester) async {
      final gate = Completer<void>();
      final flattener = WritingFlattener()..gate = gate;
      final previews = PreviewCache(
        flattener: flattener,
        directory: Directory('${dir.path}/previews-$label'),
      );
      final flat = writePng(dir, 40, 60);
      DocPage page(({ScanFilter filter, int turns}) look) =>
          pageAt(flat, filter: look.filter, quarterTurns: look.turns);
      await pumpThumbnail(tester, page(first), previews: previews);
      await pumpThumbnail(tester, page(second), previews: previews);
      await tester.runAsync(() async {
        gate.complete();
        await previews.render(page(second));
      });
      await tester.pump();

      expect(shownPath(tester), contains(shown));
      expect(
        [for (final r in flattener.renders) (r.filter, r.quarterTurns)],
        [(first.filter, first.turns), (second.filter, second.turns)],
      );
    });
  }

  testWidgets(
    'an older render finishing late never replaces the current preview',
    (tester) async {
      final flattener = WritingFlattener();
      final previews = PreviewCache(
        flattener: flattener,
        directory: Directory('${dir.path}/previews-late'),
      );
      final flat = writePng(dir, 40, 60);
      final a = pageAt(flat, filter: ScanFilter.grayscale);
      final b = pageAt(flat, filter: ScanFilter.blackWhite);
      await tester.runAsync(() => previews.render(b));
      final gate = Completer<void>();
      flattener.gate = gate;
      await pumpThumbnail(tester, a, previews: previews);
      await pumpThumbnail(tester, b, previews: previews);
      await tester.runAsync(() async {
        gate.complete();
        await previews.render(a);
      });
      await tester.pump();

      expect(shownPath(tester), contains('_blackWhite_0_'));
    },
  );
}
