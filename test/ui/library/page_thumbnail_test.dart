import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pagescan/core/model/corners.dart';
import 'package:pagescan/core/model/doc_page.dart';
import 'package:pagescan/core/model/page_outline.dart';
import 'package:pagescan/ui/library/page_thumbnail.dart';

import '../widgets/host.dart';
import 'images.dart';

DocPage pageAt(String path, {int quarterTurns = 0}) => DocPage(
  id: 'p',
  originalPath: null,
  flatPath: path,
  outline: PageOutline(Corners.inset()),
  quarterTurns: quarterTurns,
);

Future<void> pumpThumbnail(WidgetTester tester, DocPage? page) async {
  await pumpWithImages(
    tester,
    host(SizedBox(width: 100, height: 120, child: PageThumbnail(page: page))),
  );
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
}
