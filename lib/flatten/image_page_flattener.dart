import 'dart:isolate';

import '../core/model/page_outline.dart';
import '../core/model/page_size.dart';
import '../core/model/page_size_choice.dart';
import '../core/model/scan_filter.dart';
import '../core/page_flattener.dart';
import 'mesh_warp.dart';
import 'output_size.dart';
import 'page_mapping.dart';
import 'page_render.dart';
import 'raster_io.dart';

/// Pure-Dart [PageFlattener]: decode, warp or filter, and JPEG encode on a worker isolate.
final class ImagePageFlattener implements PageFlattener {
  const ImagePageFlattener();

  /// Throws [ArgumentError] for an invalid outline and [FlattenException] for an unreadable source.
  @override
  Future<PixelSize> flatten({
    required String sourcePath,
    required PageOutline outline,
    required PageSizeChoice pageSize,
    required String outputPath,
  }) {
    checkOutline(outline);
    return Isolate.run(() {
      final src = readRgb(sourcePath);
      final size = outputSize(outline, pageSize, src.width, src.height);
      final map = PageMapping(outline, src.width, src.height);
      writeJpeg(warpMesh(src, map, size.width, size.height), outputPath);
      return size;
    });
  }

  /// Also takes [maxDimension] to write a preview no larger than that on either side.
  @override
  Future<void> render({
    required String flatPath,
    required ScanFilter filter,
    required int quarterTurns,
    required String outputPath,
    int? maxDimension,
  }) {
    RangeError.checkValueInInterval(quarterTurns, 0, 3, 'quarterTurns');
    return Isolate.run(() {
      final page = renderPage(
        readRgb(flatPath),
        filter,
        quarterTurns,
        maxDimension: maxDimension,
      );
      writeJpeg(page, outputPath);
    });
  }
}
