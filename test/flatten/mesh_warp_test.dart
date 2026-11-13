import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:pagescan/core/model/corners.dart';
import 'package:pagescan/core/model/norm_point.dart';
import 'package:pagescan/core/model/page_outline.dart';
import 'package:pagescan/flatten/mesh_warp.dart';
import 'package:pagescan/flatten/page_mapping.dart';
import 'package:pagescan/imaging/homography.dart';
import 'package:pagescan/imaging/raster.dart';

void main() {
  test('a straight outline warps like v1 up to the last partial cell', () {
    // Output about the size of the quad in the photo, as flatten makes it.
    const w = 640;
    const h = 480;
    final bytes = Uint8List(w * h * 3);
    for (var y = 0; y < h; y++) {
      for (var x = 0; x < w; x++) {
        final v = 128 + 100 * math.sin(x / 20) * math.cos(y / 23);
        bytes.fillRange((y * w + x) * 3, (y * w + x) * 3 + 3, v.round());
      }
    }
    final src = Raster(w, h, 3, bytes);
    final corners = Corners(
      topLeft: const NormPoint(0.3, 0.05),
      topRight: const NormPoint(0.7, 0.1),
      bottomRight: const NormPoint(0.98, 0.95),
      bottomLeft: const NormPoint(0.02, 0.9),
    );
    const outW = 517;
    const outH = 411;
    final mesh = warpMesh(
      src,
      PageMapping(PageOutline(corners), w, h),
      outW,
      outH,
    );
    final v1 = warpPerspective(
      src,
      Homography.between(
        const [
          (0.0, 0.0),
          (outW + 0.0, 0.0),
          (outW + 0.0, outH + 0.0),
          (0.0, outH + 0.0),
        ],
        [for (final p in corners.asList) (p.x * w, p.y * h)],
      ),
      outW,
      outH,
    );
    var worst = 0;
    for (var i = 0; i < mesh.bytes.length; i++) {
      final d = (mesh.bytes[i] - v1.bytes[i]).abs();
      worst = math.max(worst, d);
    }
    expect(worst, lessThanOrEqualTo(1));
  });
}
