import 'dart:io';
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
}
