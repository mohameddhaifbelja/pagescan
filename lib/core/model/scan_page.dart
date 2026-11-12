import 'corners.dart';
import 'scan_filter.dart';

/// One captured page: its source photo, crop, filter and, once warped, the rendered image.
class ScanPage {
  const ScanPage({
    required this.id,
    required this.sourcePath,
    required this.corners,
    required this.filter,
    this.renderedPath,
  });

  final String id;
  final String sourcePath;
  final Corners corners;
  final ScanFilter filter;
  final String? renderedPath;

  /// Pass [clearRendered] to drop [renderedPath] after an edit makes it stale.
  ScanPage copyWith({
    Corners? corners,
    ScanFilter? filter,
    String? renderedPath,
    bool clearRendered = false,
  }) {
    return ScanPage(
      id: id,
      sourcePath: sourcePath,
      corners: corners ?? this.corners,
      filter: filter ?? this.filter,
      renderedPath: clearRendered ? null : renderedPath ?? this.renderedPath,
    );
  }
}
