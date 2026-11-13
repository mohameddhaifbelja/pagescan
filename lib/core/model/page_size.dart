const double _mmPerInch = 25.4;

/// A page's pixel dimensions.
class PixelSize {
  const PixelSize(this.width, this.height);

  final int width;
  final int height;

  @override
  bool operator ==(Object other) =>
      other is PixelSize && other.width == width && other.height == height;

  @override
  int get hashCode => Object.hash(width, height);

  @override
  String toString() => 'PixelSize($width x $height)';
}

/// The physical size of an output page, portrait, in millimetres.
sealed class PageSize {
  const PageSize();

  double get widthMm;
  double get heightMm;

  PixelSize toPixels(int dpi) {
    if (dpi <= 0) throw ArgumentError.value(dpi, 'dpi', 'must be positive');
    return PixelSize(
      (widthMm / _mmPerInch * dpi).round(),
      (heightMm / _mmPerInch * dpi).round(),
    );
  }
}

class A4 extends PageSize {
  const A4();

  @override
  double get widthMm => 210;
  @override
  double get heightMm => 297;

  @override
  bool operator ==(Object other) => other is A4;
  @override
  int get hashCode => (A4).hashCode;
}

class Letter extends PageSize {
  const Letter();

  @override
  double get widthMm => 215.9;
  @override
  double get heightMm => 279.4;

  @override
  bool operator ==(Object other) => other is Letter;
  @override
  int get hashCode => (Letter).hashCode;
}

class CustomPageSize extends PageSize {
  CustomPageSize(this.widthMm, this.heightMm) {
    if (!(widthMm > 0) || !widthMm.isFinite) {
      throw ArgumentError.value(widthMm, 'widthMm', 'must be positive');
    }
    if (!(heightMm > 0) || !heightMm.isFinite) {
      throw ArgumentError.value(heightMm, 'heightMm', 'must be positive');
    }
  }

  @override
  final double widthMm;
  @override
  final double heightMm;

  @override
  bool operator ==(Object other) =>
      other is CustomPageSize &&
      other.widthMm == widthMm &&
      other.heightMm == heightMm;

  @override
  int get hashCode => Object.hash(widthMm, heightMm);
}
