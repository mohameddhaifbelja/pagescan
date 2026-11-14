import 'dart:io';

import 'package:flutter/services.dart';

import '../flatten/raster_io.dart';
import '../ui/camera/photo_importer.dart';

/// The error's type with its OS errno, flatten reason or platform code; never message text, which can hold file paths.
String describeError(Object error) => switch (error) {
  FileSystemException(:final osError?) =>
    '${error.runtimeType} (errno ${osError.errorCode})',
  FlattenException(:final reason) => '${error.runtimeType} (${reason.name})',
  PhotoImportError(:final code) ||
  PlatformException(:final code) => '${error.runtimeType} ($code)',
  _ => '${error.runtimeType}',
};
