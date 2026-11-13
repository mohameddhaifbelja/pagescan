import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pagescan/core/model/corners.dart';
import 'package:pagescan/core/model/doc_page.dart';
import 'package:pagescan/core/model/page_outline.dart';
import 'package:pagescan/core/model/scan_filter.dart';
import 'package:pagescan/testing/fakes.dart';
import 'package:pagescan/ui/export/page_preview_pager.dart';
import 'package:pagescan/ui/theme/app_theme.dart';

class RecordingFlattener extends FakePageFlattener {
  final renders = <(String, ScanFilter, int)>[];
  final maxDimensions = <int?>[];

  @override
  Future<void> render({
    required String flatPath,
    required ScanFilter filter,
    required int quarterTurns,
    required String outputPath,
    int? maxDimension,
  }) async {
    renders.add((flatPath, filter, quarterTurns));
    maxDimensions.add(maxDimension);
  }
}

List<DocPage> pagesOf(int n) => [
  for (var i = 0; i < n; i++)
    DocPage(
      id: 'p$i',
      originalPath: null,
      flatPath: '/flat/$i.jpg',
      outline: PageOutline(Corners.inset()),
      filter: ScanFilter.blackWhite,
      quarterTurns: i % 4,
    ),
];

late Directory tmp;

class FailingFlattener extends RecordingFlattener {
  @override
  Future<void> render({
    required String flatPath,
    required ScanFilter filter,
    required int quarterTurns,
    required String outputPath,
    int? maxDimension,
  }) async => throw FileSystemException('unreadable ${'x' * 300}', flatPath);
}

Future<RecordingFlattener> pump(
  WidgetTester tester,
  int pageCount, {
  RecordingFlattener? using,
}) async {
  final flattener = using ?? RecordingFlattener();
  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.light,
      home: Scaffold(
        body: PagePreviewPager(
          pages: pagesOf(pageCount),
          flattener: flattener,
          previewDirectory: tmp,
        ),
      ),
    ),
  );
  return flattener;
}

double dotWidth(WidgetTester tester, int i) =>
    tester.getSize(find.byKey(ValueKey('dot-$i'))).width;

void main() {
  setUp(() => tmp = Directory.systemTemp.createTempSync('pager_test'));
  tearDown(() => tmp.deleteSync(recursive: true));

  testWidgets('renders the visible pages with their filter and rotation', (
    tester,
  ) async {
    final flattener = await pump(tester, 5);

    expect(flattener.renders.take(2), [
      ('/flat/0.jpg', ScanFilter.blackWhite, 0),
      ('/flat/1.jpg', ScanFilter.blackWhite, 1),
    ]);
    expect(find.bySemanticsLabel('Page 1 of 5'), findsOneWidget);
  });

  testWidgets('renders previews no larger than 1600 px', (tester) async {
    final flattener = await pump(tester, 2);

    expect(flattener.maxDimensions, everyElement(1600));
    expect(flattener.maxDimensions, isNotEmpty);
  });

  testWidgets('swiping moves the wide dot to the next page', (tester) async {
    await pump(tester, 5);
    expect((dotWidth(tester, 0), dotWidth(tester, 1)), (24, 8));

    await tester.fling(find.byType(PageView), const Offset(-300, 0), 1000);
    await tester.pumpAndSettle();

    expect(dotWidth(tester, 0), 8);
    expect(dotWidth(tester, 1) + dotWidth(tester, 2), 32);
  });

  testWidgets('a long document counts pages in words instead of dots', (
    tester,
  ) async {
    await pump(tester, PagePreviewPager.maxDots + 1);

    expect(find.byKey(const ValueKey('dot-0')), findsNothing);
    expect(find.text('Page 1 of 13'), findsOneWidget);
  });

  testWidgets('deletes its renders when it goes away', (tester) async {
    await pump(tester, 2);
    expect(tmp.listSync(), hasLength(1));

    await tester.pumpWidget(const SizedBox());

    expect(tmp.listSync(), isEmpty);
  });

  testWidgets('a preview that fails to render is logged once', (tester) async {
    final logged = <String?>[];
    final print = debugPrint;
    debugPrint = (message, {wrapWidth}) => logged.add(message);
    try {
      await pump(tester, 1, using: FailingFlattener());
      await tester.pumpAndSettle();
      await pump(tester, 1, using: FailingFlattener());
      await tester.pumpAndSettle();
    } finally {
      debugPrint = print;
    }

    expect(logged, hasLength(1));
    expect(logged.single, startsWith('Preview of /flat/0.jpg failed: '));
    expect(logged.single!.length, lessThanOrEqualTo(100));
  });

  testWidgets('going away after its folder is gone is not an error', (
    tester,
  ) async {
    await pump(tester, 1);
    tmp.deleteSync(recursive: true);

    await tester.pumpWidget(const SizedBox());

    expect(tester.takeException(), isNull);
    tmp.createSync();
  });
}
