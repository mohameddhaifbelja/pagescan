import 'dart:io';

import 'package:image/image.dart' as img;

import '../imaging/raster.dart';

enum FlattenFailure { sourceMissing, sourceUndecodable }

/// Why a flatten or render could not read its source.
final class FlattenException implements Exception {
  const FlattenException(this.reason, this.message);

  final FlattenFailure reason;
  final String message;

  @override
  String toString() => 'FlattenException(${reason.name}): $message';
}

const _jpegQuality = 95;

/// Decodes [path] upright to RGB; the decoder's own image is dropped before this returns.
Raster readRgb(String path) {
  final file = File(path);
  if (!file.existsSync()) {
    throw FlattenException(FlattenFailure.sourceMissing, path);
  }
  final img.Image? decoded;
  try {
    decoded = img.decodeImage(file.readAsBytesSync());
  } on RangeError catch (e) {
    throw FlattenException(FlattenFailure.sourceUndecodable, '$path: $e');
  } on FormatException catch (e) {
    throw FlattenException(FlattenFailure.sourceUndecodable, '$path: $e');
  }
  if (decoded == null) {
    throw FlattenException(FlattenFailure.sourceUndecodable, path);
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

/// Encodes [raster] as a JPEG at [path], replacing it only once fully written.
void writeJpeg(Raster raster, String path) {
  final image = img.Image.fromBytes(
    width: raster.width,
    height: raster.height,
    bytes: raster.bytes.buffer,
    numChannels: raster.channels,
  );
  // The JPEG encoder reads one-channel pixels as red only, so widen gray to RGB.
  final rgb = raster.channels == 1 ? image.convert(numChannels: 3) : image;
  // A truncated JPEG still decodes, so a half-written file must never sit at [path].
  File('$path.tmp')
    ..writeAsBytesSync(img.encodeJpg(rgb, quality: _jpegQuality), flush: true)
    ..renameSync(path);
}
