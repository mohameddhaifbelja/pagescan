import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:pagescan/core/model/page_size.dart';
import 'package:pagescan/imaging/image_header.dart';

void main() {
  late Directory dir;

  setUp(() => dir = Directory.systemTemp.createTempSync('image_header_test'));
  tearDown(() => dir.deleteSync(recursive: true));

  String write(String name, List<int> bytes) =>
      (File('${dir.path}/$name')..writeAsBytesSync(bytes)).path;

  test('reads the size of a JPEG, behind an EXIF block, and of a PNG', () {
    final image = img.Image(width: 30, height: 70);
    final exif = img.Image(width: 9, height: 5)..exif.imageIfd['Make'] = 'X';

    expect(
      readPixelSize(write('a.jpg', img.encodeJpg(image))),
      const PixelSize(30, 70),
    );
    expect(
      readPixelSize(write('b.jpg', img.encodeJpg(exif))),
      const PixelSize(9, 5),
    );
    expect(
      readPixelSize(write('c.png', img.encodePng(image))),
      const PixelSize(30, 70),
    );
  });

  test('a missing, empty, cut or foreign file has no size', () {
    final jpeg = img.encodeJpg(img.Image(width: 3, height: 3));

    expect(readPixelSize('${dir.path}/none.jpg'), isNull);
    expect(readPixelSize(write('empty.jpg', [])), isNull);
    expect(readPixelSize(write('cut.jpg', jpeg.sublist(0, 20))), isNull);
    expect(readPixelSize(write('text.jpg', 'not an image'.codeUnits)), isNull);
  });
}
