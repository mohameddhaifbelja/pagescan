import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:image/image.dart' as img;

import '../core/model/corners.dart';
import '../core/model/page_size.dart';
import '../core/model/scan_filter.dart';
import '../core/page_warper.dart';
import 'homography.dart';
import 'raster.dart';

enum WarpFailure {
  sourceMissing,
  sourceUndecodable,
  nonConvexQuad,
  invalidOutputSize,
}

/// Why [ImagePageWarper.warp] refused or failed.
final class WarpException implements Exception {
  const WarpException(this.reason, this.message);

  final WarpFailure reason;
  final String message;

  @override
  String toString() => 'WarpException(${reason.name}): $message';
}

const _jpegQuality = 95;

/// Pure-Dart [PageWarper]: decode, homography warp, filter and JPEG encode on a worker isolate.
final class ImagePageWarper implements PageWarper {
  const ImagePageWarper();

  @override
  Future<void> warp({
    required String sourcePath,
    required Corners corners,
    required PixelSize output,
    required ScanFilter filter,
    required String outputPath,
  }) async {
    if (output.width <= 0 || output.height <= 0) {
      throw WarpException(WarpFailure.invalidOutputSize, '$output');
    }
    final finite = corners.asList.every((p) => p.x.isFinite && p.y.isFinite);
    if (!finite || !corners.isConvex) {
      throw WarpException(WarpFailure.nonConvexQuad, '$corners');
    }
    final jpeg = await Isolate.run(
      () => _render(sourcePath, corners, output, filter),
    );
    await File(outputPath).writeAsBytes(jpeg, flush: true);
  }
}

Uint8List _render(
  String sourcePath,
  Corners corners,
  PixelSize output,
  ScanFilter filter,
) {
  final src = _decodeUpright(sourcePath);
  final w = output.width.toDouble();
  final h = output.height.toDouble();
  final toSource = Homography.between(
    [(0, 0), (w, 0), (w, h), (0, h)],
    [for (final p in corners.asList) (p.x * src.width, p.y * src.height)],
  );
  final warped = warpPerspective(src, toSource, output.width, output.height);
  final page = switch (filter) {
    ScanFilter.original => warped,
    ScanFilter.enhance => throw UnsupportedError('v1 has no enhance filter'),
    ScanFilter.grayscale => toGrayscale(warped),
    ScanFilter.blackWhite => binarize(toGrayscale(warped)),
  };
  final image = img.Image.fromBytes(
    width: page.width,
    height: page.height,
    bytes: page.bytes.buffer,
    numChannels: page.channels,
  );
  // The JPEG encoder reads one-channel pixels as red only, so widen gray to RGB.
  final rgb = page.channels == 1 ? image.convert(numChannels: 3) : image;
  return img.encodeJpg(rgb, quality: _jpegQuality);
}

Raster _decodeUpright(String path) {
  final file = File(path);
  if (!file.existsSync()) {
    throw WarpException(WarpFailure.sourceMissing, path);
  }
  final decoded = img.decodeImage(file.readAsBytesSync());
  if (decoded == null) {
    throw WarpException(WarpFailure.sourceUndecodable, path);
  }
  // decodeJpg already bakes EXIF orientation and clears the tag; only other formats keep it.
  final upright = decoded.exif.imageIfd.hasOrientation
      ? img.bakeOrientation(decoded)
      : decoded;
  return Raster(
    upright.width,
    upright.height,
    3,
    upright.getBytes(order: img.ChannelOrder.rgb),
  );
}
