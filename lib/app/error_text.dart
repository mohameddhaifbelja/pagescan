import 'package:flutter/services.dart';

import '../core/error_text.dart' as core;
import '../flatten/raster_io.dart';
import '../ui/camera/photo_importer.dart';

/// The error's type with its OS errno, flatten reason or platform code; never message text, which can hold file paths.
String describeError(Object error) => switch (error) {
  FlattenException(:final reason) => '${error.runtimeType} (${reason.name})',
  PhotoImportError(:final code) ||
  PlatformException(:final code) => '${error.runtimeType} ($code)',
  _ => core.describeError(error),
};
