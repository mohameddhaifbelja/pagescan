import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:pagescan/core/model/scan_filter.dart';
import 'package:pagescan/ui/workspace/preview_cache.dart';

import 'fakes.dart';

void main() {
  late Directory dir;
  late WritingFlattener flattener;
  late PreviewCache cache;

  setUp(() {
    dir = Directory.systemTemp.createTempSync('preview_cache_test');
    flattener = WritingFlattener();
    cache = PreviewCache(
      flattener: flattener,
      directory: Directory('${dir.path}/previews'),
    );
  });

  tearDown(() => dir.deleteSync(recursive: true));

  test(
    'renders a page once with its filter and turns, then serves it from disk',
    () async {
      final page = realPage(
        dir,
        'p1',
        filter: ScanFilter.grayscale,
        quarterTurns: 1,
      );
      expect(cache.cached(page), isNull);

      final file = await cache.render(page);

      expect(file.existsSync(), isTrue);
      expect(cache.cached(page)!.path, file.path);
      expect(flattener.renders.single.filter, ScanFilter.grayscale);
      expect(flattener.renders.single.quarterTurns, 1);
      expect(flattener.renders.single.flatPath, page.flatPath);
      expect(flattener.renders.single.maxDimension, 1600);
      await cache.render(page);
      expect(flattener.renders, hasLength(1));
    },
  );

  test(
    'a new filter, turn or flat file is a cache miss; a newer flat file drops older previews',
    () async {
      final page = realPage(dir, 'p1', filter: ScanFilter.enhance);
      final first = await cache.render(page);

      expect(
        cache.cached(page.copyWith(filter: ScanFilter.blackWhite)),
        isNull,
      );
      expect(cache.cached(page.copyWith(quarterTurns: 2)), isNull);
      File(
        page.flatPath,
      ).setLastModifiedSync(DateTime.now().add(const Duration(hours: 1)));
      expect(cache.cached(page), isNull);

      await cache.render(page);
      expect(first.existsSync(), isFalse);
      expect(Directory('${dir.path}/previews/p1').listSync(), hasLength(1));
    },
  );

  test('concurrent requests for one preview share a single render', () async {
    final page = realPage(dir, 'p1', filter: ScanFilter.enhance);
    flattener.gate = Completer<void>();

    final a = cache.render(page);
    final b = cache.render(page);
    flattener.gate!.complete();

    expect((await a).path, (await b).path);
    expect(flattener.renders, hasLength(1));
  });

  test('a page whose flat file is missing fails loudly', () {
    final page = realPage(dir, 'p1');
    File(page.flatPath).deleteSync();

    expect(() => cache.cached(page), throwsA(isA<FileSystemException>()));
  });

  test('a late render keeps the preview the page shows again', () async {
    final a = realPage(dir, 'p1', filter: ScanFilter.grayscale);
    final shown = await cache.render(a);
    flattener.gate = Completer<void>();

    final b = cache.render(a.copyWith(filter: ScanFilter.enhance));
    expect(cache.cached(a)!.path, shown.path);
    flattener.gate!.complete();
    await b;

    expect(shown.existsSync(), isTrue);
  });

  test('an original, unturned page is its own flat file', () async {
    final page = realPage(dir, 'p1');

    expect(cache.cached(page)!.path, page.flatPath);
    expect((await cache.render(page)).path, page.flatPath);
    expect(flattener.renders, isEmpty);
  });

  test('forget deletes every preview of a page', () async {
    final page = realPage(dir, 'p1', filter: ScanFilter.grayscale);
    final file = await cache.render(page);

    cache.forget('p1');

    expect(file.existsSync(), isFalse);
    expect(Directory('${dir.path}/previews/p1').existsSync(), isFalse);
    expect(() => cache.forget('p1'), returnsNormally);
  });

  test(
    'a new flat file made in the same second drops the old previews',
    () async {
      final page = realPage(dir, 'p1', filter: ScanFilter.enhance);
      final old = await cache.render(page);
      final retaken = '${dir.path}/retaken.png';
      writePng(retaken);
      File(retaken).setLastModifiedSync(File(page.flatPath).lastModifiedSync());

      final fresh = await cache.render(page.copyWith(flatPath: retaken));

      expect(old.existsSync(), isFalse);
      expect(
        Directory('${dir.path}/previews/p1').listSync().map((f) => f.path),
        [fresh.path],
      );
    },
  );
}
