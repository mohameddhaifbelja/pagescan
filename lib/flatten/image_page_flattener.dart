import 'dart:io';
import 'dart:isolate';

import '../core/model/page_outline.dart';
import '../core/model/page_size.dart';
import '../core/model/page_size_choice.dart';
import '../core/model/scan_filter.dart';
import '../core/page_flattener.dart';
import '../imaging/raster.dart';
import 'mesh_warp.dart';
import 'output_size.dart';
import 'page_mapping.dart';
import 'page_render.dart';
import 'raster_io.dart';
import 'serial_queue.dart';

/// Pure-Dart [PageFlattener]: decode, warp or filter, and JPEG encode on a worker isolate, one job at a time.
final class ImagePageFlattener implements PageFlattener {
  const ImagePageFlattener();

  /// The longest side of the preview kept next to each flat page.
  static const previewMaxDimension = 1600;

  /// Where the preview of the flat page at [flatPath] is kept.
  static String previewPathFor(String flatPath) =>
      '$flatPath$flatPreviewSuffix';

  // Each job holds a whole decoded photo, so jobs run one after another to bound memory.
  static final _queue = SerialQueue();

  /// Throws [ArgumentError] for an invalid outline and [FlattenException] for an unreadable source.
  @override
  Future<PixelSize> flatten({
    required String sourcePath,
    required PageOutline outline,
    required PageSizeChoice pageSize,
    required String outputPath,
  }) async {
    checkOutline(outline);
    return _queue.run(
      () => Isolate.run(() {
        final src = readRgb(sourcePath);
        final size = outputSize(
          outline,
          pageSize,
          src.width,
          src.height,
          focal35mm: readFocal35mm(sourcePath),
        );
        final map = PageMapping(outline, src.width, src.height);
        final flat = warpMesh(src, map, size.width, size.height);
        writeJpeg(flat, outputPath);
        writeJpeg(
          shrinkToFit(flat, previewMaxDimension),
          previewPathFor(outputPath),
        );
        return size;
      }),
    );
  }

  /// Up to [previewMaxDimension], a [maxDimension] render reads the kept preview instead of the full page.
  @override
  Future<void> render({
    required String flatPath,
    required ScanFilter filter,
    required int quarterTurns,
    required String outputPath,
    int? maxDimension,
  }) async {
    RangeError.checkValueInInterval(quarterTurns, 0, 3, 'quarterTurns');
    if (maxDimension != null && maxDimension < 1) {
      throw ArgumentError.value(maxDimension, 'maxDimension', 'must be >= 1');
    }
    final fromPreview =
        maxDimension != null && maxDimension <= previewMaxDimension;
    await _queue.run(
      () => Isolate.run(() {
        final page = renderPage(
          fromPreview ? _readPreview(flatPath) : readRgb(flatPath),
          filter,
          quarterTurns,
          maxDimension: maxDimension,
        );
        writeJpeg(page, outputPath);
      }),
    );
  }
}

/// Reads the preview of [flatPath], rebuilding it when missing, damaged or older than the flat page.
Raster _readPreview(String flatPath) {
  final preview = File(ImagePageFlattener.previewPathFor(flatPath));
  final flat = File(flatPath);
  if (preview.existsSync() &&
      flat.existsSync() &&
      !preview.lastModifiedSync().isBefore(flat.lastModifiedSync()) &&
      _endsWithJpegEnd(preview)) {
    try {
      return readRgb(preview.path);
    } on FlattenException {
      // A damaged preview is only a cache; rebuild it from the flat page below.
    }
  }
  final small = shrinkToFit(
    readRgb(flatPath),
    ImagePageFlattener.previewMaxDimension,
  );
  writeJpeg(small, preview.path);
  return small;
}

/// A cut-off JPEG still decodes, so only a file ending in the end-of-image marker counts as whole.
bool _endsWithJpegEnd(File file) {
  final length = file.lengthSync();
  if (length < 2) return false;
  final reader = file.openSync();
  try {
    reader.setPositionSync(length - 2);
    final tail = reader.readSync(2);
    return tail[0] == 0xFF && tail[1] == 0xD9;
  } finally {
    reader.closeSync();
  }
}
