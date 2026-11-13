import 'dart:typed_data';

import '../imaging/raster.dart';
import 'page_mapping.dart';

const _cell = 8;

/// Renders a [width] x [height] RGB page by sampling [src] bilinearly where [map] sends each pixel centre.
///
/// [map] is evaluated exactly on a node grid every [_cell] px and interpolated linearly in between.
Raster warpMesh(Raster src, PageMapping map, int width, int height) {
  final cols = (width + _cell - 1) ~/ _cell + 1;
  final rows = (height + _cell - 1) ~/ _cell + 1;
  final nodes = Float64List(cols * rows * 2);
  for (var j = 0; j < rows; j++) {
    for (var i = 0; i < cols; i++) {
      final (x, y) = map.apply(i * _cell / width, j * _cell / height);
      nodes[(j * cols + i) * 2] = x;
      nodes[(j * cols + i) * 2 + 1] = y;
    }
  }
  final out = Uint8List(width * height * 3);
  final s = src.bytes;
  final maxX = (src.width - 1).toDouble();
  final maxY = (src.height - 1).toDouble();
  var o = 0;
  for (var py = 0; py < height; py++) {
    final gy = (py + 0.5) / _cell;
    final j = gy.floor();
    final fy = gy - j;
    for (var px = 0; px < width; px++) {
      final gx = (px + 0.5) / _cell;
      final i = gx.floor();
      final fx = gx - i;
      final a = (j * cols + i) * 2;
      final b = a + cols * 2;
      double lerp2(int k) {
        final top = nodes[a + k] * (1 - fx) + nodes[a + 2 + k] * fx;
        final bot = nodes[b + k] * (1 - fx) + nodes[b + 2 + k] * fx;
        return top * (1 - fy) + bot * fy;
      }

      // Source edge coordinates to pixel-centre coordinates, kept inside the image.
      final x = (lerp2(0) - 0.5).clamp(0.0, maxX);
      final y = (lerp2(1) - 0.5).clamp(0.0, maxY);
      final x0 = x.floor();
      final y0 = y.floor();
      final x1 = x0 < maxX ? x0 + 1 : x0;
      final y1 = y0 < maxY ? y0 + 1 : y0;
      final wx = x - x0;
      final wy = y - y0;
      final r0 = y0 * src.width;
      final r1 = y1 * src.width;
      for (var c = 0; c < 3; c++) {
        final top = s[(r0 + x0) * 3 + c] * (1 - wx) + s[(r0 + x1) * 3 + c] * wx;
        final bot = s[(r1 + x0) * 3 + c] * (1 - wx) + s[(r1 + x1) * 3 + c] * wx;
        out[o++] = (top * (1 - wy) + bot * wy).round();
      }
    }
  }
  return Raster(width, height, 3, out);
}
