import 'dart:io';

import 'package:image/image.dart' as img;
import 'package:pagescan/core/model/page_outline.dart';
import 'package:pagescan/core/model/page_size.dart';
import 'package:pagescan/core/model/page_size_choice.dart';
import 'package:pagescan/core/model/scan_filter.dart';
import 'package:pagescan/core/page_flattener.dart';

/// Writes a small solid JPEG of [width] x [height] to [path].
String writeJpeg(String path, {int width = 60, int height = 80}) {
  final image = img.Image(width: width, height: height)
    ..clear(img.ColorRgb8(200, 210, 220));
  File(path).writeAsBytesSync(img.encodeJpg(image));
  return path;
}

/// A [PageFlattener] whose render really rotates the flat JPEG and records every call.
class WritingFlattener implements PageFlattener {
  WritingFlattener({this.onRender, this.corruptOutputFor = const {}});

  /// Runs before each render; throw from it to fail that page.
  final Future<void> Function(String flatPath)? onRender;

  /// Flat paths whose render writes bytes that are not a JPEG.
  final Set<String> corruptOutputFor;
  final renders = <({String flatPath, ScanFilter filter, int quarterTurns})>[];

  @override
  Future<PixelSize> flatten({
    required String sourcePath,
    required PageOutline outline,
    required PageSizeChoice pageSize,
    required String outputPath,
  }) => throw UnimplementedError('export never flattens');

  @override
  Future<void> render({
    required String flatPath,
    required ScanFilter filter,
    required int quarterTurns,
    required String outputPath,
    int? maxDimension,
  }) async {
    await onRender?.call(flatPath);
    renders.add((
      flatPath: flatPath,
      filter: filter,
      quarterTurns: quarterTurns,
    ));
    if (corruptOutputFor.contains(flatPath)) {
      File(outputPath).writeAsBytesSync([1, 2, 3]);
      return;
    }
    final flat = img.decodeJpg(File(flatPath).readAsBytesSync())!;
    final turned = img.copyRotate(flat, angle: 90 * quarterTurns);
    File(outputPath).writeAsBytesSync(img.encodeJpg(turned));
  }
}
