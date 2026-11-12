import 'model/corners.dart';
import 'model/page_size.dart';
import 'model/scan_filter.dart';

/// Warps the quad at [corners] to a JPEG of exactly [output] pixels at [outputPath].
abstract interface class PageWarper {
  Future<void> warp({
    required String sourcePath,
    required Corners corners,
    required PixelSize output,
    required ScanFilter filter,
    required String outputPath,
  });
}
