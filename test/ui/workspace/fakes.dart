import 'dart:async';
import 'dart:io';

import 'package:image/image.dart' as img;
import 'package:pagescan/core/model/doc_page.dart';
import 'package:pagescan/core/model/page_outline.dart';
import 'package:pagescan/core/model/page_size.dart';
import 'package:pagescan/core/model/page_size_choice.dart';
import 'package:pagescan/core/model/scan_filter.dart';
import 'package:pagescan/core/page_flattener.dart';
import 'package:pagescan/core/model/corners.dart';
import 'package:pagescan/testing/fakes.dart' show RenderCall;

/// A [PageFlattener] whose renders write a small real PNG, synchronously unless [gate] holds them.
class WritingFlattener implements PageFlattener {
  final renders = <RenderCall>[];

  /// While set, renders wait for it before writing.
  Completer<void>? gate;

  @override
  Future<PixelSize> flatten({
    required String sourcePath,
    required PageOutline outline,
    required PageSizeChoice pageSize,
    required String outputPath,
  }) async => throw UnimplementedError('the workspace never flattens');

  @override
  Future<void> render({
    required String flatPath,
    required ScanFilter filter,
    required int quarterTurns,
    required String outputPath,
    int? maxDimension,
  }) async {
    renders.add((
      flatPath: flatPath,
      filter: filter,
      quarterTurns: quarterTurns,
      outputPath: outputPath,
      maxDimension: maxDimension,
    ));
    await gate?.future;
    quarterTurns.isOdd
        ? writePng(outputPath, width: 6, height: 4)
        : writePng(outputPath);
  }
}

/// Writes a white PNG to [path], 4 x 6 unless sized.
void writePng(String path, {int width = 4, int height = 6}) => File(path)
  ..parent.createSync(recursive: true)
  ..writeAsBytesSync(img.encodePng(img.Image(width: width, height: height)));

/// A page whose flat image is a real file under [dir].
DocPage realPage(
  Directory dir,
  String id, {
  ScanFilter filter = ScanFilter.original,
  int quarterTurns = 0,
  bool withOriginal = true,
}) {
  final flat = '${dir.path}/flat/$id.jpg';
  final original = '${dir.path}/original/$id.jpg';
  writePng(flat);
  if (withOriginal) writePng(original);
  return DocPage(
    id: id,
    originalPath: withOriginal ? original : null,
    flatPath: flat,
    outline: PageOutline(Corners.inset()),
    filter: filter,
    quarterTurns: quarterTurns,
  );
}
