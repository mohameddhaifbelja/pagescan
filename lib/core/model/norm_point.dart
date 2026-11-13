/// A point in normalized image coordinates, where (0, 0) is the top-left and (1, 1) the bottom-right.
class NormPoint {
  const NormPoint(this.x, this.y);

  /// Parses the `[x, y]` pair written by [toJson].
  factory NormPoint.fromJson(Object? json) {
    final [x as num, y as num] = json as List<Object?>;
    return NormPoint(x.toDouble(), y.toDouble());
  }

  final double x;
  final double y;

  bool get isInsideImage => x >= 0 && x <= 1 && y >= 0 && y <= 1;

  List<double> toJson() => [x, y];

  @override
  bool operator ==(Object other) =>
      other is NormPoint && other.x == x && other.y == y;

  @override
  int get hashCode => Object.hash(x, y);

  @override
  String toString() => 'NormPoint($x, $y)';
}
