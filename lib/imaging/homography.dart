/// A 2D point as `(x, y)`.
typedef Point2 = (double, double);

/// A projective map of the plane, `p' = H p` in homogeneous coordinates with `h33 = 1`.
final class Homography {
  const Homography._(this._h);

  /// The map sending each of the four [from] points onto the matching [to] point.
  factory Homography.between(List<Point2> from, List<Point2> to) {
    if (from.length != 4 || to.length != 4) {
      throw ArgumentError('needs exactly 4 point pairs');
    }
    // Each pair gives two rows of the 8x8 system for h11..h32:
    // x' = (h11 x + h12 y + h13) / (h31 x + h32 y + 1), likewise y'.
    final rows = <List<double>>[];
    for (var i = 0; i < 4; i++) {
      final (x, y) = from[i];
      final (u, v) = to[i];
      rows
        ..add([x, y, 1, 0, 0, 0, -u * x, -u * y, u])
        ..add([0, 0, 0, x, y, 1, -v * x, -v * y, v]);
    }
    return Homography._([..._solve(rows), 1]);
  }

  final List<double> _h;

  Point2 apply(double x, double y) {
    final w = _h[6] * x + _h[7] * y + _h[8];
    return (
      (_h[0] * x + _h[1] * y + _h[2]) / w,
      (_h[3] * x + _h[4] * y + _h[5]) / w,
    );
  }
}

/// Solves an augmented n x (n+1) system by Gaussian elimination with partial pivoting.
List<double> _solve(List<List<double>> m) {
  final n = m.length;
  for (var col = 0; col < n; col++) {
    var pivot = col;
    for (var r = col + 1; r < n; r++) {
      if (m[r][col].abs() > m[pivot][col].abs()) pivot = r;
    }
    if (m[pivot][col].abs() < 1e-12) {
      throw ArgumentError('points are degenerate (three are collinear)');
    }
    final tmp = m[col];
    m[col] = m[pivot];
    m[pivot] = tmp;
    for (var r = 0; r < n; r++) {
      if (r == col) continue;
      final f = m[r][col] / m[col][col];
      for (var c = col; c <= n; c++) {
        m[r][c] -= f * m[col][c];
      }
    }
  }
  return [for (var r = 0; r < n; r++) m[r][n] / m[r][r]];
}
