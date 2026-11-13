import 'dart:io';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:pagescan/core/model/page_size.dart';
import 'package:pagescan/export/jpeg_pdf_exporter.dart';
import 'package:pagescan/export/pdf_export_exception.dart';

const _exporter = JpegPdfExporter();
late Directory tmp;

/// Writes a noisy JPEG so quality changes move its size.
String writeJpeg(
  String name, {
  int width = 210,
  int height = 297,
  int quality = 95,
}) {
  final rng = Random(name.hashCode);
  final image = img.Image(width: width, height: height);
  for (final p in image) {
    p.setRgb(rng.nextInt(256), rng.nextInt(256), rng.nextInt(256));
  }
  final file = File('${tmp.path}/$name.jpg')
    ..writeAsBytesSync(img.encodeJpg(image, quality: quality));
  return file.path;
}

Future<List<int>> exportPdf(
  List<String> paths, {
  PageSize pageSize = const A4(),
  int jpegQuality = 100,
}) async {
  final out = '${tmp.path}/out.pdf';
  await _exporter.export(
    pageImagePaths: paths,
    pageSize: pageSize,
    jpegQuality: jpegQuality,
    outputPath: out,
  );
  return File(out).readAsBytesSync();
}

List<List<double>> mediaBoxes(List<int> pdf) =>
    RegExp(
      r'/MediaBox\s*\[([^\]]*)\]',
    ).allMatches(String.fromCharCodes(pdf)).map((m) {
      return m
          .group(1)!
          .trim()
          .split(RegExp(r'\s+'))
          .map(double.parse)
          .toList();
    }).toList();

int fileSize(String path) => File(path).lengthSync();

void main() {
  setUp(() => tmp = Directory.systemTemp.createTempSync('pdf_export_test'));
  tearDown(() => tmp.deleteSync(recursive: true));

  test('writes one page per image', () async {
    final pdf = await exportPdf([writeJpeg('a'), writeJpeg('b')]);

    expect(mediaBoxes(pdf), hasLength(2));
  });

  for (final (name, size) in [
    ('A4', const A4()),
    ('Letter', const Letter()),
    ('custom', CustomPageSize(100, 150)),
  ]) {
    test('$name pages are exactly the page size in points', () async {
      final pdf = await exportPdf([writeJpeg('a')], pageSize: size);

      final box = mediaBoxes(pdf).single;
      expect(box[0], 0);
      expect(box[1], 0);
      expect(box[2], closeTo(size.widthMm * 72 / 25.4, 0.01));
      expect(box[3], closeTo(size.heightMm * 72 / 25.4, 0.01));
    });
  }

  test('embeds the JPEG bytes unchanged at quality 100', () async {
    final paths = [writeJpeg('a'), writeJpeg('b'), writeJpeg('c')];
    final pdf = await exportPdf(paths);

    final text = String.fromCharCodes(pdf);
    expect('/DCTDecode'.allMatches(text), hasLength(3));
    final jpegBytes = paths.map(fileSize).reduce((a, b) => a + b);
    expect(pdf.length - jpegBytes, lessThan(3000));
    final source = File(paths.first).readAsBytesSync();
    expect(_indexOf(pdf, source), isNonNegative);
  });

  test('a lower quality yields a smaller PDF', () async {
    final paths = [writeJpeg('a'), writeJpeg('b')];
    final full = await exportPdf(paths);
    final low = await exportPdf(paths, jpegQuality: 40);

    expect(low.length, lessThan(full.length * 0.8));
    expect(String.fromCharCodes(low), contains('/DCTDecode'));
  });

  test('rejects an empty page list', () {
    expect(exportPdf([]), throwsA(isA<NoPagesException>()));
  });

  for (final quality in [0, 101]) {
    test('rejects jpeg quality $quality', () {
      expect(
        exportPdf([writeJpeg('a')], jpegQuality: quality),
        throwsA(isA<InvalidJpegQualityException>()),
      );
    });
  }

  test('rejects a missing image', () {
    expect(
      exportPdf(['${tmp.path}/nope.jpg']),
      throwsA(isA<PageImageMissingException>()),
    );
  });

  test('rejects an image that is not a JPEG', () {
    final path = '${tmp.path}/bad.jpg';
    File(path).writeAsStringSync('not a jpeg');

    expect(exportPdf([path]), throwsA(isA<PageImageUndecodableException>()));
  });

  for (final quality in [100, 80]) {
    test('rejects a truncated JPEG at quality $quality', () {
      final path = writeTruncatedJpeg();

      expect(
        exportPdf([path], jpegQuality: quality),
        throwsA(isA<PageImageUndecodableException>()),
      );
    });
  }

  for (final (seed, error) in [(11, 'LateError'), (73, '_TypeError')]) {
    test('rejects a damaged JPEG whose decoder throws $error', () {
      final path = writeDamagedJpeg(seed);
      expect(
        () => img.decodeJpg(File(path).readAsBytesSync()),
        throwsA(
          allOf(isNot(isA<RangeError>()), isNot(isA<img.ImageException>())),
        ),
        reason: 'the fixture must still hit the catch-all, not a typed error',
      );

      expect(
        exportPdf([path], jpegQuality: 80),
        throwsA(isA<PageImageUndecodableException>()),
      );
    });
  }

  test('embeds the bytes at quality 100 without decoding them', () async {
    final path = writeDamagedJpeg(11);

    final pdf = await exportPdf([path]);

    expect(_indexOf(pdf, File(path).readAsBytesSync()), isNonNegative);
  });

  test('rejects a JPEG with no frame header at quality 100', () {
    final path = '${tmp.path}/headless.jpg';
    File(path).writeAsBytesSync([0xFF, 0xD8, ...'garbage'.codeUnits]);

    expect(exportPdf([path]), throwsA(isA<PageImageUndecodableException>()));
  });

  test('rejects a frame header cut off before the end marker', () {
    final path = '${tmp.path}/short.jpg';
    File(
      path,
    ).writeAsBytesSync([0xFF, 0xD8, 0xFF, 0xC0, 0x00, 0x11, 0xFF, 0xD9]);

    expect(exportPdf([path]), throwsA(isA<PageImageUndecodableException>()));
  });

  test('keeps the original when the re-encode would be larger', () async {
    final path = writeJpeg('low', quality: 30);

    final pdf = await exportPdf([path], jpegQuality: 90);

    expect(_indexOf(pdf, File(path).readAsBytesSync()), isNonNegative);
  });
}

/// A real JPEG cut to its first 300 bytes: headers intact, image data gone.
String writeTruncatedJpeg() {
  final bytes = File(writeJpeg('whole')).readAsBytesSync();
  return (File(
    '${tmp.path}/truncated.jpg',
  )..writeAsBytesSync(bytes.sublist(0, 300))).path;
}

/// A real JPEG with 5 header bytes overwritten; seeds 11 and 73 break the decoder.
String writeDamagedJpeg(int seed) {
  final bytes = File(writeJpeg('whole')).readAsBytesSync();
  final rng = Random(seed);
  for (var k = 0; k < 5; k++) {
    bytes[2 + rng.nextInt(400)] = rng.nextInt(256);
  }
  return (File('${tmp.path}/damaged.jpg')..writeAsBytesSync(bytes)).path;
}

int _indexOf(List<int> haystack, List<int> needle) {
  outer:
  for (var i = 0; i <= haystack.length - needle.length; i++) {
    for (var j = 0; j < needle.length; j++) {
      if (haystack[i + j] != needle[j]) continue outer;
    }
    return i;
  }
  return -1;
}
