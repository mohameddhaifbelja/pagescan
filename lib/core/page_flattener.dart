import 'model/page_outline.dart';
import 'model/page_size.dart';
import 'model/page_size_choice.dart';
import 'model/scan_filter.dart';

/// A flattener may keep a small preview of a flat page at its path plus this suffix; the store keeps it while it keeps the page.
const flatPreviewSuffix = '.preview.jpg';

/// Turns a photo into a flat page image, and a flat page into what the user sees and exports.
abstract interface class PageFlattener {
  /// Writes the colour page inside [outline] of [sourcePath], flattened to [pageSize]'s proportions, to [outputPath]; throws [ArgumentError] when ![PageOutline.isValid].
  Future<PixelSize> flatten({
    required String sourcePath,
    required PageOutline outline,
    required PageSizeChoice pageSize,
    required String outputPath,
  });

  /// Writes [flatPath] with [filter] applied and turned [quarterTurns] clockwise to [outputPath], shrunk so neither side exceeds [maxDimension] when given.
  Future<void> render({
    required String flatPath,
    required ScanFilter filter,
    required int quarterTurns,
    required String outputPath,
    int? maxDimension,
  });
}
