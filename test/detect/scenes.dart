import 'dart:io';
import 'dart:math';

import 'package:image/image.dart' as img;
import 'package:pagescan/core/model/norm_point.dart';

const sceneWidth = 600;
const sceneHeight = 800;

/// A grey [background] with a [pageGrey] polygon through normalised [page] points.
img.Image scene(
  List<NormPoint> page, {
  int background = 40,
  int pageGrey = 245,
  int width = sceneWidth,
  int height = sceneHeight,
}) {
  final image = img.Image(width: width, height: height);
  img.fill(image, color: img.ColorRgb8(background, background, background));
  return paint(image, page, grey: pageGrey);
}

/// Paints a polygon through normalised points over [image].
img.Image paint(img.Image image, List<NormPoint> polygon, {int grey = 245}) {
  if (polygon.isEmpty) return image;
  return img.fillPolygon(
    image,
    vertices: [
      for (final p in polygon) img.Point(p.x * image.width, p.y * image.height),
    ],
    color: img.ColorRgb8(grey, grey, grey),
  );
}

/// Paints a grey rectangle given in normalised coordinates.
img.Image block(
  img.Image image,
  int grey, {
  double x0 = 0,
  double y0 = 0,
  double x1 = 1,
  double y1 = 1,
}) => img.fillRect(
  image,
  x1: (x0 * image.width).round(),
  y1: (y0 * image.height).round(),
  x2: (x1 * image.width).round() - 1,
  y2: (y1 * image.height).round() - 1,
  color: img.ColorRgb8(grey, grey, grey),
);

/// Scales every pixel by [factor] at its normalised position, for shadows and lighting falloff.
img.Image shade(img.Image image, double Function(double x, double y) factor) {
  for (final p in image) {
    final v = (p.r * factor(p.x / image.width, p.y / image.height))
        .round()
        .clamp(0, 255);
    p.setRgb(v, v, v);
  }
  return image;
}

/// Points along a straight side from [a] to [b] that bows [bow] (normalised, to the left of a-b) at [shape].
List<NormPoint> bowedSide(
  NormPoint a,
  NormPoint b,
  double bow, {
  double Function(double t) shape = _arch,
}) {
  final (dx, dy) = (b.x - a.x, b.y - a.y);
  final length = sqrt(dx * dx + dy * dy);
  final (nx, ny) = (dy / length, -dx / length);
  return [
    for (var k = 0; k <= 60; k++)
      NormPoint(
        a.x + dx * k / 60 + nx * bow * shape(k / 60),
        a.y + dy * k / 60 + ny * bow * shape(k / 60),
      ),
  ];
}

double _arch(double t) => sin(pi * t);

/// Writes [image] as a JPEG in [dir] and returns its path.
String saveJpg(Directory dir, img.Image image, String name) => (File(
  '${dir.path}/$name.jpg',
)..writeAsBytesSync(img.encodeJpg(image, quality: 92))).path;
