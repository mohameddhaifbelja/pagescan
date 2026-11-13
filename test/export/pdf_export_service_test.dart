import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:pagescan/core/model/corners.dart';
import 'package:pagescan/core/model/page_size.dart';
import 'package:pagescan/core/model/scan_filter.dart';
import 'package:pagescan/core/model/scan_page.dart';
import 'package:pagescan/core/pdf_exporter.dart';
import 'package:pagescan/export/pdf_export_exception.dart';
import 'package:pagescan/export/pdf_export_service.dart';
import 'package:pagescan/session/scan_session.dart';

class RecordingExporter implements PdfExporter {
  List<String>? paths;
  PageSize? pageSize;
  int? quality;
  String? output;

  @override
  Future<void> export({
    required List<String> pageImagePaths,
    required PageSize pageSize,
    required int jpegQuality,
    required String outputPath,
  }) async {
    paths = pageImagePaths;
    this.pageSize = pageSize;
    quality = jpegQuality;
    output = outputPath;
  }
}

ScanPage page(String id, {String? rendered}) => ScanPage(
  id: id,
  sourcePath: '/src/$id.jpg',
  corners: Corners.inset(),
  filter: ScanFilter.original,
  renderedPath: rendered,
);

void main() {
  late RecordingExporter exporter;
  late List<String> shared;
  late PdfExportService service;

  setUp(() {
    exporter = RecordingExporter();
    shared = [];
    service = PdfExportService(
      exporter: exporter,
      documentsDirectory: () async => Directory('/docs'),
      share: (path) async => shared.add(path),
    );
  });

  test('exports rendered pages in order into documents, then shares', () async {
    final session = ScanSession()
      ..add(page('a', rendered: '/r/a.jpg'))
      ..add(page('b', rendered: '/r/b.jpg'))
      ..setPageSize(const Letter());

    final path = await service.exportAndShare(
      session,
      jpegQuality: 70,
      fileName: 'Receipts',
    );

    expect(path, '/docs/Receipts.pdf');
    expect(exporter.paths, ['/r/a.jpg', '/r/b.jpg']);
    expect(exporter.pageSize, const Letter());
    expect(exporter.quality, 70);
    expect(exporter.output, path);
    expect(shared, [path]);
  });

  test('throws and shares nothing when a page is not rendered', () async {
    final session = ScanSession()
      ..add(page('a', rendered: '/r/a.jpg'))
      ..add(page('b'));

    await expectLater(
      service.exportAndShare(session, jpegQuality: 80, fileName: 'x'),
      throwsA(isA<PageNotRenderedException>()),
    );
    expect(exporter.paths, isNull);
    expect(shared, isEmpty);
  });

  for (final (input, expected) in [
    ('Tax 2026', 'Tax 2026.pdf'),
    ('../../etc/passwd', 'etc_passwd.pdf'),
    ('a/b:c*?.PDF', 'a_b_c.pdf'),
    ('  .hidden  ', 'hidden.pdf'),
    ('Reçu été', 'Reçu été.pdf'),
    ('فاتورة ٢٠٢٦', 'فاتورة ٢٠٢٦.pdf'),
    ('हिन्दी', 'हिन्दी.pdf'),
    ('e\u0301te', 'e\u0301te.pdf'),
    ('中' * 120, '${'中' * 60}.pdf'),
    ('${'a' * 59}\u{20000}${'b' * 50}', '${'a' * 59}\u{20000}.pdf'),
  ]) {
    test('sanitises "$input" to "$expected"', () async {
      final session = ScanSession()..add(page('a', rendered: '/r/a.jpg'));

      final path = await service.exportAndShare(
        session,
        jpegQuality: 80,
        fileName: input,
      );

      expect(path, '/docs/$expected');
      expect(utf8.encode(expected).length, lessThanOrEqualTo(255));
    });
  }

  test('rejects a file name with nothing usable', () async {
    final session = ScanSession()..add(page('a', rendered: '/r/a.jpg'));

    await expectLater(
      service.exportAndShare(session, jpegQuality: 80, fileName: ' /.. '),
      throwsA(isA<InvalidFileNameException>()),
    );
  });

  test('refuses to overwrite an existing PDF and shares nothing', () async {
    final dir = Directory.systemTemp.createTempSync('export_service_test');
    addTearDown(() => dir.deleteSync(recursive: true));
    final existing = File('${dir.path}/Receipts.pdf')..writeAsStringSync('old');
    service = PdfExportService(
      exporter: exporter,
      documentsDirectory: () async => dir,
      share: (path) async => shared.add(path),
    );
    final session = ScanSession()..add(page('a', rendered: '/r/a.jpg'));

    await expectLater(
      service.exportAndShare(session, jpegQuality: 80, fileName: 'Receipts'),
      throwsA(
        isA<PdfAlreadyExistsException>().having(
          (e) => e.message,
          'message',
          contains('Pick another name'),
        ),
      ),
    );
    expect(exporter.paths, isNull);
    expect(shared, isEmpty);
    expect(existing.readAsStringSync(), 'old');
  });

  test('reports a saved PDF whose sharing failed', () async {
    service = PdfExportService(
      exporter: exporter,
      documentsDirectory: () async => Directory('/docs'),
      share: (_) async => throw const FileSystemException('no share target'),
    );
    final session = ScanSession()..add(page('a', rendered: '/r/a.jpg'));

    await expectLater(
      service.exportAndShare(session, jpegQuality: 80, fileName: 'Receipts'),
      throwsA(
        isA<PdfShareFailedException>()
            .having((e) => e.pdfPath, 'pdfPath', '/docs/Receipts.pdf')
            .having(
              (e) => e.message,
              'message',
              startsWith('Saved Receipts.pdf'),
            ),
      ),
    );
    expect(exporter.output, '/docs/Receipts.pdf');
  });
}
