import 'dart:typed_data';

import 'model/page_outline.dart';

/// A grayscale preview frame: [height] rows of [rowStride] bytes, of which the first [width] are pixels.
class LumaFrame {
  LumaFrame({
    required this.bytes,
    required this.width,
    required this.height,
    required this.rowStride,
  }) {
    if (width < 1 ||
        height < 1 ||
        rowStride < width ||
        bytes.length < rowStride * (height - 1) + width) {
      throw ArgumentError(
        '${bytes.length} bytes do not hold a ${width}x$height frame of stride $rowStride',
      );
    }
  }

  final Uint8List bytes;
  final int width;
  final int height;
  final int rowStride;
}

/// Thrown by [PageDetector.detect] when the photo cannot be read or decoded.
class UnreadableImageException implements Exception {
  UnreadableImageException(this.path);

  final String path;

  @override
  String toString() => 'UnreadableImageException: cannot decode $path';
}

/// Finds a page; outlines are normalized to the image or frame exactly as given.
abstract interface class PageDetector {
  /// Finds the page in a still photo; null when none is found; throws [UnreadableImageException] when the photo cannot be read.
  Future<PageOutline?> detect(String imagePath);

  /// Finds the page in a live preview frame; null when none is found.
  Future<PageOutline?> detectFrame(LumaFrame frame);
}
