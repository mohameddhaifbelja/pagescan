import 'model/corners.dart';

/// Finds a page's corners in a photo; returns null when no page is found.
abstract interface class CornerDetector {
  Future<Corners?> detect(String imagePath);
}
