import 'dart:io';
import 'dart:typed_data';

import 'package:image/image.dart' as img;

import '../imaging/raster.dart';

enum FlattenFailure {
  sourceMissing,
  sourceUndecodable,

  /// The source declares more pixels than the cap of 8192 x 6144.
  sourceTooLarge,
}

/// Why a flatten or render could not read its source.
final class FlattenException implements Exception {
  const FlattenException(this.reason, this.message);

  final FlattenFailure reason;
  final String message;

  @override
  String toString() => 'FlattenException(${reason.name}): $message';
}

const _jpegQuality = 95;

/// Larger photos are refused: a tiny file can declare a size that takes gigabytes to decode.
const _maxPixels = 8192 * 6144;

/// Whether a photo of [width] x [height] is within the pixel cap; a 50 MP sensor frame is.
bool withinPixelCap(int width, int height) => width * height <= _maxPixels;

/// Decodes [path] upright to RGB; the decoder's own image is dropped before this returns.
Raster readRgb(String path) {
  final file = File(path);
  if (!file.existsSync()) {
    throw FlattenException(FlattenFailure.sourceMissing, path);
  }
  final img.Image? decoded;
  try {
    decoded = _decodeCapped(file.readAsBytesSync(), path);
  } on FlattenException {
    rethrow;
  } on Exception catch (e, stack) {
    Error.throwWithStackTrace(
      FlattenException(FlattenFailure.sourceUndecodable, '$path: $e'),
      stack,
    );
  } on Error catch (e, stack) {
    // image 4.10.2 throws RangeError, StateError, TypeError and LateError on corrupt bytes.
    Error.throwWithStackTrace(
      FlattenException(FlattenFailure.sourceUndecodable, '$path: $e'),
      stack,
    );
  }
  if (decoded == null) {
    throw FlattenException(FlattenFailure.sourceUndecodable, path);
  }
  // decodeJpg already bakes EXIF orientation and clears the tag; only other formats keep it.
  final upright = decoded.exif.imageIfd.hasOrientation
      ? img.bakeOrientation(decoded)
      : decoded;
  // Palette and 16-bit images would hand back indices or two bytes per channel.
  final rgb8 = upright.convert(format: img.Format.uint8, numChannels: 3);
  return Raster(
    rgb8.width,
    rgb8.height,
    3,
    rgb8.getBytes(order: img.ChannelOrder.rgb),
  );
}

/// The 35 mm equivalent focal length in the EXIF of the JPEG at [path], or null without one.
int? readFocal35mm(String path) {
  final img.ExifData? exif;
  try {
    exif = img.decodeJpgExif(File(path).readAsBytesSync());
  } on FileSystemException {
    return null;
  } on RangeError {
    // A cut-off EXIF block reads past its end; the photo then just has no focal.
    return null;
  }
  return exif?.exifIfd[_focal35mmTag]?.toInt();
}

const _focal35mmTag = 0xA405;

/// Checks the size the header declares against [_maxPixels] before decoding.
img.Image? _decodeCapped(Uint8List bytes, String path) {
  final decoder = img.findDecoderForData(bytes);
  if (decoder == null) return null;
  final info = decoder.startDecode(bytes);
  if (info != null && !withinPixelCap(info.width, info.height)) {
    throw FlattenException(
      FlattenFailure.sourceTooLarge,
      '$path: ${info.width}x${info.height} is over $_maxPixels pixels',
    );
  }
  return decoder.decode(bytes);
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
  final tmp = File('$path.tmp')
    ..writeAsBytesSync(img.encodeJpg(rgb, quality: _jpegQuality), flush: true);
  try {
    tmp.renameSync(path);
  } on FileSystemException {
    tmp.deleteSync();
    rethrow;
  }
}
