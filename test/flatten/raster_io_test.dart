import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:pagescan/flatten/raster_io.dart';
import 'package:pagescan/imaging/raster.dart';

void main() {
  late Directory dir;

  setUp(() => dir = Directory.systemTemp.createTempSync('raster_io_test'));
  tearDown(() => dir.deleteSync(recursive: true));

  Matcher failsWith(FlattenFailure reason) => throwsA(
    isA<FlattenException>().having((e) => e.reason, 'reason', reason),
  );

  test('a missing file fails as sourceMissing', () {
    expect(
      () => readRgb('${dir.path}/nope.jpg'),
      failsWith(FlattenFailure.sourceMissing),
    );
  });

  test('a file that is not an image fails as sourceUndecodable', () {
    final path = '${dir.path}/junk.jpg';
    File(path).writeAsStringSync('not an image');
    expect(() => readRgb(path), failsWith(FlattenFailure.sourceUndecodable));
  });

  test('an empty file fails as sourceUndecodable', () {
    final path = '${dir.path}/empty.jpg';
    File(path).writeAsBytesSync(const []);
    expect(() => readRgb(path), failsWith(FlattenFailure.sourceUndecodable));
  });

  test('corrupted JPEG, PNG and GIF bytes fail only as sourceUndecodable', () {
    final image = img.Image(width: 64, height: 48);
    for (var y = 0; y < 48; y++) {
      for (var x = 0; x < 64; x++) {
        image.setPixelRgb(x, y, x * 4, y * 5, 128);
      }
    }
    final random = math.Random(9);
    final path = '${dir.path}/corrupt';
    for (final full in [
      img.encodeJpg(image),
      img.encodePng(image),
      img.encodeGif(image),
    ]) {
      for (var k = 0; k < 150; k++) {
        final bytes = Uint8List.fromList(full);
        for (var m = 0; m < 1 + random.nextInt(20); m++) {
          bytes[8 + random.nextInt(bytes.length - 8)] = random.nextInt(256);
        }
        final cut = k.isEven ? bytes : bytes.sublist(0, k * full.length ~/ 150);
        File(path).writeAsBytesSync(cut);
        try {
          readRgb(path);
        } on FlattenException catch (e) {
          expect(e.reason, FlattenFailure.sourceUndecodable);
        }
      }
    }
  });

  test('palette and 16-bit PNGs are read as 8-bit RGB', () {
    final red = img.Image(width: 10, height: 6, format: img.Format.uint16);
    for (final pixel in red) {
      pixel.setRgb(65535, 0, 0);
    }
    final palette = img.quantize(
      img.Image(width: 10, height: 6)..clear(img.ColorRgb8(0, 0, 255)),
      numberOfColors: 4,
    );
    for (final (png, rgb) in [
      (img.encodePng(red), [255, 0, 0]),
      (img.encodePng(palette), [0, 0, 255]),
    ]) {
      final path = '${dir.path}/x.png';
      File(path).writeAsBytesSync(png);
      final raster = readRgb(path);
      expect(raster.bytes.length, 10 * 6 * 3);
      expect(raster.bytes.sublist(0, 3), rgb);
      expect(raster.bytes.sublist(raster.bytes.length - 3), rgb);
    }
  });

  test('a decoder failure keeps the decoder stack trace', () {
    final path = '${dir.path}/empty.jpg';
    File(path).writeAsBytesSync(const []);
    try {
      readRgb(path);
      fail('read an empty file');
    } on FlattenException catch (_, stack) {
      expect(stack.toString(), contains('package:image/'));
    }
  });

  test('a decoder exception keeps the decoder stack trace', () {
    final png = img.encodePng(img.Image(width: 8, height: 8));
    png[32] ^= 0xFF; // Last byte of the IHDR checksum.
    final path = '${dir.path}/bad_crc.png';
    File(path).writeAsBytesSync(png);
    try {
      readRgb(path);
      fail('read a PNG with a broken IHDR checksum');
    } on FlattenException catch (e, stack) {
      expect(e.message, contains('ImageException'));
      expect(stack.toString(), contains('package:image/'));
    }
  });

  test('the pixel cap admits a full 50 MP sensor frame', () {
    expect(withinPixelCap(8160, 6120), isTrue);
    expect(withinPixelCap(8160, 6144), isTrue);
    expect(withinPixelCap(8192, 6145), isFalse);
  });

  test(
    'a header declaring over the pixel cap is rejected without decoding',
    () {
      final jpeg = img.encodeJpg(img.Image(width: 8, height: 8));
      var sof = 2;
      while (jpeg[sof] != 0xFF || jpeg[sof + 1] != 0xC0) {
        sof++;
      }
      // Height then width, big-endian, after marker, length and precision.
      jpeg.setAll(sof + 5, [6400 >> 8, 6400 & 0xFF, 8000 >> 8, 8000 & 0xFF]);
      final path = '${dir.path}/huge.jpg';
      File(path).writeAsBytesSync(jpeg);
      final clock = Stopwatch()..start();
      expect(() => readRgb(path), failsWith(FlattenFailure.sourceTooLarge));
      expect(clock.elapsed, lessThan(const Duration(seconds: 2)));
    },
  );

  test('writing leaves only the final file', () {
    final path = '${dir.path}/out.jpg';
    writeJpeg(Raster(4, 4, 3, Uint8List(48)), path);
    expect(File(path).existsSync(), isTrue);
    expect(dir.listSync().map((e) => e.path), isNot(contains('$path.tmp')));
  });

  test('a failed write leaves no file at the final path', () {
    final path = '${dir.path}/out.jpg';
    final tmp = Directory('$path.tmp')..createSync();
    expect(
      () => writeJpeg(Raster(4, 4, 3, Uint8List(48)), path),
      throwsA(isA<FileSystemException>()),
    );
    expect(File(path).existsSync(), isFalse);
    tmp.deleteSync();
  });

  test('a failed rename removes the temporary file', () {
    final path = '${dir.path}/out.jpg';
    Directory(path).createSync();
    expect(
      () => writeJpeg(Raster(4, 4, 3, Uint8List(48)), path),
      throwsA(isA<FileSystemException>()),
    );
    expect(File('$path.tmp').existsSync(), isFalse);
  });

  test('a JPEG with an EXIF quarter turn is read upright', () {
    final image = img.Image(width: 16, height: 8);
    for (var y = 0; y < 8; y++) {
      for (var x = 0; x < 16; x++) {
        x < 8
            ? image.setPixelRgb(x, y, 255, 0, 0)
            : image.setPixelRgb(x, y, 0, 0, 255);
      }
    }
    image.exif.imageIfd.orientation = 6;
    final path = '${dir.path}/turned.jpg';
    File(path).writeAsBytesSync(img.encodeJpg(image, quality: 100));
    final raster = readRgb(path);
    expect((raster.width, raster.height), (8, 16));
    final top = (2 * raster.width + 4) * 3;
    expect(
      raster.bytes[top],
      greaterThan(200),
      reason: 'the left half is now on top',
    );
    expect(raster.bytes[top + 2], lessThan(60));
  });

  test('a gray raster is written as a gray RGB JPEG', () {
    final path = '${dir.path}/gray.jpg';
    writeJpeg(Raster(8, 8, 1, Uint8List(64)..fillRange(0, 64, 180)), path);
    final back = readRgb(path);
    expect((back.width, back.height), (8, 8));
    for (final v in back.bytes) {
      expect(v, closeTo(180, 3));
    }
  });

  test('the 35 mm equivalent focal length is read from the EXIF', () {
    final image = img.Image(width: 8, height: 6);
    image.exif.exifIfd[0xA405] = img.IfdValueShort(13);
    final path = '${dir.path}/ultrawide.jpg';
    File(path).writeAsBytesSync(img.encodeJpg(image));
    expect(readFocal35mm(path), 13);
  });

  test('a photo without the focal tag, or not a JPEG, gives no focal', () {
    final plain = '${dir.path}/plain.jpg';
    File(plain).writeAsBytesSync(img.encodeJpg(img.Image(width: 8, height: 6)));
    final png = '${dir.path}/plain.png';
    File(png).writeAsBytesSync(img.encodePng(img.Image(width: 8, height: 6)));
    final junk = '${dir.path}/junk.jpg';
    File(junk).writeAsStringSync('not an image');
    expect(readFocal35mm(plain), isNull);
    expect(readFocal35mm(png), isNull);
    expect(readFocal35mm(junk), isNull);
  });
}
