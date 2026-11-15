import 'dart:io';

/// The error's type, with its OS errno for a file error; never message text, which can hold file paths.
String describeError(Object error) => switch (error) {
  FileSystemException(:final osError?) =>
    '${error.runtimeType} (errno ${osError.errorCode})',
  _ => '${error.runtimeType}',
};
