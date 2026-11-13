import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:pagescan/core/model/corners.dart';
import 'package:pagescan/core/model/doc_page.dart';
import 'package:pagescan/core/model/page_outline.dart';
import 'package:pagescan/core/model/page_size.dart';
import 'package:pagescan/core/model/page_size_choice.dart';
import 'package:pagescan/core/model/scan_document.dart';
import 'package:pagescan/core/model/scan_filter.dart';
import 'package:pagescan/export/document_exporter.dart';
import 'package:pagescan/export/export_exception.dart';
import 'package:pagescan/export/pdf_layout.dart';

import 'writing_flattener.dart';

const a4Long = 297 * 72 / 25.4;
const a4Short = 210 * 72 / 25.4;

late Directory tmp;
late Directory work;
late Directory out;

DocPage flatPage(
  String id, {
  int width = 60,
  int height = 80,
  int quarterTurns = 0,
  ScanFilter filter = ScanFilter.original,
}) => DocPage(
  id: id,
  originalPath: null,
  flatPath: writeJpeg('${tmp.path}/$id.jpg', width: width, height: height),
  outline: PageOutline(Corners.inset()),
  filter: filter,
  quarterTurns: quarterTurns,
);

ScanDocument docOf(
  List<DocPage> pages, {
  PageSizeChoice pageSize = const AutoPageSize(),
}) => ScanDocument(
  id: 'd',
  name: 'Doc',
  createdAt: DateTime(2026),
  updatedAt: DateTime(2026),
  pageSize: pageSize,
  pages: pages,
);

Future<ExportedFiles> run(
  ScanDocument doc, {
  WritingFlattener? flattener,
  String fileName = 'Bills',
  ExportFormat format = ExportFormat.pdf,
  void Function(int page, int pageCount)? onPage,
  ExportCancellation? cancellation,
  PdfWriter writePdf = writeDocumentPdf,
}) =>
    DocumentExporter(
      flattener: flattener ?? WritingFlattener(),
      workDirectory: work,
      outputDirectory: out,
      writePdf: writePdf,
    ).export(
      doc,
      fileName: fileName,
      format: format,
      onPage: onPage,
      cancellation: cancellation,
    );

/// Width and height of every page, from the MediaBox values of the PDF at [path].
List<(double, double)> pageSizes(String path) =>
    RegExp(
      r'/MediaBox\s*\[([^\]]*)\]',
    ).allMatches(String.fromCharCodes(File(path).readAsBytesSync())).map((m) {
      final v = m.group(1)!.trim().split(RegExp(r'\s+'));
      return (double.parse(v[2]), double.parse(v[3]));
    }).toList();

Matcher sizeOf(double width, double height) => isA<(double, double)>()
    .having((s) => s.$1, 'width', closeTo(width, 0.01))
    .having((s) => s.$2, 'height', closeTo(height, 0.01));

List<String> namesIn(Directory dir) => dir.existsSync()
    ? (dir.listSync().map((e) => e.uri.pathSegments.last).toList()..sort())
    : [];

void main() {
  setUp(() {
    tmp = Directory.systemTemp.createTempSync('document_exporter_test');
    work = Directory('${tmp.path}/work');
    out = Directory('${tmp.path}/out');
  });
  tearDown(() => tmp.deleteSync(recursive: true));

  group('pdf page size', () {
    test('auto pages take the image shape, long side A4', () async {
      final result = await run(
        docOf([
          flatPage('receipt', width: 60, height: 240),
          flatPage('wide', width: 240, height: 60),
        ]),
      );

      expect(pageSizes(result.paths.single), [
        sizeOf(a4Long / 4, a4Long),
        sizeOf(a4Long, a4Long / 4),
      ]);
    });

    for (final (name, size) in [
      ('A4', const A4()),
      ('Letter', const Letter()),
      ('custom', CustomPageSize(100, 150)),
    ]) {
      test('$name turns to match the image', () async {
        final result = await run(
          docOf([
            flatPage('tall', width: 60, height: 80),
            flatPage('wide', width: 80, height: 60),
          ], pageSize: FixedPageSize(size)),
        );

        final w = size.widthMm * 72 / 25.4;
        final h = size.heightMm * 72 / 25.4;
        expect(pageSizes(result.paths.single), [sizeOf(w, h), sizeOf(h, w)]);
      });
    }

    test('a quarter turn is rendered and sizes the page', () async {
      final flattener = WritingFlattener();
      final result = await run(
        docOf([
          flatPage(
            'p',
            width: 60,
            height: 240,
            quarterTurns: 1,
            filter: ScanFilter.grayscale,
          ),
        ]),
        flattener: flattener,
      );

      expect(flattener.renders.single.quarterTurns, 1);
      expect(flattener.renders.single.filter, ScanFilter.grayscale);
      expect(pageSizes(result.paths.single), [sizeOf(a4Long, a4Long / 4)]);
    });
  });

  test('a fixed size fits the image without distortion and centres it', () {
    final p = placeOnPage(const FixedPageSize(A4()), 100, 100);

    expect(p.pageWidth, closeTo(a4Short, 0.01));
    expect(p.pageHeight, closeTo(a4Long, 0.01));
    expect(p.width, closeTo(a4Short, 0.01));
    expect(p.height, closeTo(a4Short, 0.01));
    expect(p.x, 0);
    expect(p.y, closeTo((a4Long - a4Short) / 2, 0.01));
  });

  test('images mode writes one JPEG per page named after the file', () async {
    final result = await run(
      docOf([flatPage('a'), flatPage('b', quarterTurns: 1)]),
      fileName: 'Bills/2026',
      format: ExportFormat.images,
    );

    expect(namesIn(out), ['Bills_2026-1.jpg', 'Bills_2026-2.jpg']);
    expect(result.paths, [
      '${out.path}/Bills_2026-1.jpg',
      '${out.path}/Bills_2026-2.jpg',
    ]);
    final second = img.decodeJpg(File(result.paths[1]).readAsBytesSync())!;
    expect((second.width, second.height), (80, 60));
    expect(result.pageCount, 2);
  });

  for (final (raw, expected) in [
    ('Bills/2026', 'Bills_2026.pdf'),
    ('Report.pdf', 'Report.pdf'),
    ('  ', 'Scan.pdf'),
    ('///', 'Scan.pdf'),
  ]) {
    test('file name "$raw" becomes $expected', () async {
      final result = await run(docOf([flatPage('a')]), fileName: raw);

      expect(result.paths.single, '${out.path}/$expected');
      expect(namesIn(out), [expected]);
    });
  }

  for (final (raw, expected) in [
    ('Tax 2026', 'Tax 2026'),
    ('../../etc/passwd', 'etc_passwd'),
    ('a/b:c*?.PDF', 'a_b_c'),
    ('  .hidden  ', 'hidden'),
    ('Reçu été', 'Reçu été'),
    ('e\u0301te', 'e\u0301te'),
    ('中' * 120, '中' * 60),
    ('${'a' * 59}\u{20000}${'b' * 50}', '${'a' * 59}\u{20000}'),
    ('Report.jpg', 'Report'),
    ('Report.JPEG ', 'Report'),
    ('${'a' * 59}.bbb', 'a' * 59),
    (' /.. ', 'Scan'),
    ('Report.pdf.', 'Report'),
    ('.pdf', 'Scan'),
    ('\u{1F600}.pdf', 'Scan'),
    ('\u2764\uFE0F', 'Scan'),
  ]) {
    test('exportBaseName("$raw") is "$expected"', () {
      expect(exportBaseName(raw), expected);
    });
  }

  test('reports each page and leaves no work files', () async {
    final seen = <(int, int)>[];
    await run(
      docOf([flatPage('a'), flatPage('b')]),
      onPage: (page, count) => seen.add((page, count)),
    );

    expect(seen, [(1, 2), (2, 2)]);
    expect(namesIn(work), isEmpty);
  });

  test('a document without pages is refused', () async {
    await expectLater(run(docOf([])), throwsA(isA<NoPagesToExportException>()));
  });

  test('a page that fails to render names the page and cleans up', () async {
    final second = flatPage('b');
    final flattener = WritingFlattener(
      onRender: (flat) async {
        if (flat == second.flatPath) {
          throw const FileSystemException('disk full');
        }
      },
    );

    await expectLater(
      run(docOf([flatPage('a'), second]), flattener: flattener),
      throwsA(
        isA<PageRenderException>().having((e) => e.pageNumber, 'page', 2),
      ),
    );
    expect(namesIn(work), isEmpty);
    expect(namesIn(out), isEmpty);
  });

  test('an unreadable page keeps the earlier PDF', () async {
    out.createSync(recursive: true);
    File('${out.path}/Bills.pdf').writeAsStringSync('earlier export');
    final bad = flatPage('b');

    await expectLater(
      run(
        docOf([flatPage('a'), bad]),
        flattener: WritingFlattener(corruptOutputFor: {bad.flatPath}),
      ),
      throwsA(
        isA<PageRenderException>().having((e) => e.pageNumber, 'page', 2),
      ),
    );
    expect(File('${out.path}/Bills.pdf').readAsStringSync(), 'earlier export');
    expect(namesIn(out), ['Bills.pdf']);
    expect(namesIn(work), isEmpty);
  });

  test('a crash mid-write keeps the earlier PDF', () async {
    out.createSync(recursive: true);
    File('${out.path}/Bills.pdf').writeAsStringSync('earlier export');
    Future<void> crashingWriter(
      List<String> _,
      PageSizeChoice _,
      String path,
    ) async {
      File(path).writeAsStringSync('%PDF-1.4 half');
      throw const FileSystemException('device lost power');
    }

    await expectLater(
      run(docOf([flatPage('a')]), writePdf: crashingWriter),
      throwsA(isA<FileSystemException>()),
    );
    expect(File('${out.path}/Bills.pdf').readAsStringSync(), 'earlier export');
    expect(namesIn(out), ['Bills.pdf']);
    expect(namesIn(work), isEmpty);
  });

  test('cancelling during the last page writes nothing', () async {
    final cancellation = ExportCancellation();
    var wrote = false;

    await expectLater(
      run(
        docOf([flatPage('a')]),
        flattener: WritingFlattener(
          onRender: (_) async => cancellation.cancel(),
        ),
        cancellation: cancellation,
        writePdf: (_, _, _) async => wrote = true,
      ),
      throwsA(isA<ExportCancelledException>()),
    );
    expect(wrote, isFalse);
    expect(namesIn(out), isEmpty);
  });

  test('cancelling during the PDF write keeps nothing', () async {
    final cancellation = ExportCancellation();
    Future<void> slowWriter(
      List<String> pages,
      PageSizeChoice size,
      String path,
    ) async {
      await writeDocumentPdf(pages, size, path);
      cancellation.cancel();
    }

    await expectLater(
      run(
        docOf([flatPage('a')]),
        cancellation: cancellation,
        writePdf: slowWriter,
      ),
      throwsA(isA<ExportCancelledException>()),
    );
    expect(namesIn(out), isEmpty);
    expect(namesIn(work), isEmpty);
  });

  test('cancelling stops before the next page and cleans up', () async {
    final cancellation = ExportCancellation();
    final flattener = WritingFlattener(
      onRender: (_) async => cancellation.cancel(),
    );

    await expectLater(
      run(
        docOf([flatPage('a'), flatPage('b')]),
        flattener: flattener,
        cancellation: cancellation,
      ),
      throwsA(isA<ExportCancelledException>()),
    );
    expect(flattener.renders, hasLength(1));
    expect(namesIn(work), isEmpty);
    expect(namesIn(out), isEmpty);
  });
}
