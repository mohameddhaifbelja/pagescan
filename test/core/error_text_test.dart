import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:pagescan/core/error_text.dart';

void main() {
  test('a file error is described by its errno, not its path', () {
    final text = describeError(
      const FileSystemException('x', '/secret_zz/file', OSError('no', 13)),
    );

    expect(text, 'FileSystemException (errno 13)');
  });

  test('a file error without an OS error is its type only', () {
    expect(
      describeError(const FileSystemException('x', '/secret_zz/file')),
      'FileSystemException',
    );
  });

  test('any other error is its type only', () {
    expect(describeError(StateError('doc 123 is gone')), 'StateError');
  });
}
