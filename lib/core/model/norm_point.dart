/// A point in normalized image coordinates, where (0, 0) is the top-left and (1, 1) the bottom-right.
class NormPoint {
  const NormPoint(this.x, this.y);

  final double x;
  final double y;

  @override
  bool operator ==(Object other) =>
      other is NormPoint && other.x == x && other.y == y;

  @override
  int get hashCode => Object.hash(x, y);

  @override
  String toString() => 'NormPoint($x, $y)';
}
