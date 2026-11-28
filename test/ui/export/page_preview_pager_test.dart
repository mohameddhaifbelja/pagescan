import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pagescan/core/model/corners.dart';
import 'package:pagescan/core/model/doc_page.dart';
import 'package:pagescan/core/model/page_outline.dart';
import 'package:pagescan/core/model/scan_filter.dart';
import 'package:pagescan/flatten/raster_io.dart';
import 'package:pagescan/testing/fakes.dart';
import 'package:pagescan/ui/export/page_preview_pager.dart';
import 'package:pagescan/ui/theme/app_theme.dart';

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

class FailingFlattener extends FakePageFlattener {
  FailingFlattener([this.error]);

  final Exception? error;

  @override
  Future<void> render({
    required String flatPath,
    required ScanFilter filter,
    required int quarterTurns,
    required String outputPath,
    int? maxDimension,
  }) async =>
      throw error ??
          FileSystemException(
            'unreadable ${'x' * 300}',
            flatPath,
            const OSError('No such file', 2),
          );
}

/// Renders only when [release] completes, writing a real file as the app's flattener does.
class LateFlattener extends FakePageFlattener {
  final release = Completer<void>();

  @override
  Future<void> render({
    required String flatPath,
    required ScanFilter filter,
    required int quarterTurns,
    required String outputPath,
    int? maxDimension,
  }) async {
    await release.future;
    File(outputPath).writeAsBytesSync([0]);
  }
}

Future<List<String?>> logsOf(Future<void> Function() body) async {
  final logged = <String?>[];
  final print = debugPrint;
  debugPrint = (message, {wrapWidth}) => logged.add(message);
  try {
    await body();
  } finally {
    debugPrint = print;
  }
  return logged;
}

Future<FakePageFlattener> pump(
  WidgetTester tester,
  int pageCount, {
  FakePageFlattener? using,
}) async {
  final flattener = using ?? FakePageFlattener();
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

    expect(
      [
        for (final r in flattener.renders.take(2))
          (r.flatPath, r.filter, r.quarterTurns),
      ],
      [
        ('/flat/0.jpg', ScanFilter.blackWhite, 0),
        ('/flat/1.jpg', ScanFilter.blackWhite, 1),
      ],
    );
    expect(find.bySemanticsLabel('Page 1 of 5'), findsOneWidget);
  });

  for (final width in [412.0, 915.0]) {
    testWidgets('renders previews at the card height on a $width dp window', (
      tester,
    ) async {
      tester.view.devicePixelRatio = 2.625;
      tester.view.physicalSize = Size(width * 2.625, 412 * 2.625);
      addTearDown(tester.view.reset);
      final flattener = await pump(tester, 2);

      final card = tester.getSize(find.byType(FutureBuilder<String>).first);
      expect(card.height, 256);
      final sizes = [for (final r in flattener.renders) r.maxDimension];
      expect(sizes, [672, 672]);
    });
  }

  testWidgets('a wider window renders nothing new', (tester) async {
    tester.view.devicePixelRatio = 2.625;
    tester.view.physicalSize = const Size(412 * 2.625, 915 * 2.625);
    addTearDown(tester.view.reset);
    final flattener = await pump(tester, 2);
    final before = flattener.renders.length;

    for (var width = 420; width <= 915; width += 20) {
      tester.view.physicalSize = Size(width * 2.625, 412 * 2.625);
      await tester.pump();
    }

    expect(flattener.renders.length, before);
  });

  testWidgets('swiping moves the wide dot to the next page', (tester) async {
    await pump(tester, 5);
    expect((dotWidth(tester, 0), dotWidth(tester, 1)), (24, 8));

    await tester.fling(find.byType(PageView), const Offset(-300, 0), 1000);
    await tester.pumpAndSettle();

    expect(dotWidth(tester, 0), 8);
    expect(dotWidth(tester, 1) + dotWidth(tester, 2), 32);
  });

  for (final count in [2, 3]) {
    testWidgets('swiping to the end of $count pages widens the last dot', (
      tester,
    ) async {
      await pump(tester, count);

      for (var i = 1; i < count; i++) {
        await tester.fling(find.byType(PageView), const Offset(-300, 0), 1000);
        await tester.pumpAndSettle();
      }

      expect(dotWidth(tester, count - 1), 24);
      expect(dotWidth(tester, count - 2), 8);
    });
  }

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

  testWidgets('a failed preview is logged once by type and errno only', (
    tester,
  ) async {
    final logged = await logsOf(() async {
      await pump(tester, 1, using: FailingFlattener());
      await tester.pumpAndSettle();
      await pump(tester, 1, using: FailingFlattener());
      await tester.pumpAndSettle();
    });

    expect(logged, ['Preview failed: FileSystemException (errno 2)']);
  });

  testWidgets('an unreadable page is logged by its flatten reason', (
    tester,
  ) async {
    final logged = await logsOf(() async {
      await pump(
        tester,
        1,
        using: FailingFlattener(
          const FlattenException(
            FlattenFailure.sourceUndecodable,
            '/flat/0.jpg: bad',
          ),
        ),
      );
      await tester.pumpAndSettle();
    });

    expect(logged, ['Preview failed: FlattenException (sourceUndecodable)']);
  });

  testWidgets('a render that ends after the pager went away is not logged', (
    tester,
  ) async {
    final flattener = LateFlattener();
    final logged = await logsOf(() async {
      await pump(tester, 1, using: flattener);
      await tester.pumpWidget(const SizedBox());
      await tester.runAsync(() async {
        flattener.release.complete();
        await Future<void>.delayed(Duration.zero);
      });
      await tester.pump();
    });

    expect(logged, isEmpty);
  });

  testWidgets('going away after its folder is gone is not an error', (
    tester,
  ) async {
    await pump(tester, 1);
    tmp.deleteSync(recursive: true);

    final logged = await logsOf(() => tester.pumpWidget(const SizedBox()));
    tmp.createSync();

    expect(tester.takeException(), isNull);
    expect(logged, [
      'Preview folder not deleted: PathNotFoundException (errno 2)',
    ]);
  });
}
