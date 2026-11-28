import 'dart:io';
import 'dart:typed_data';

import '../core/model/page_size.dart';

/// Bytes read from the start of a file; enough for the app's own JPEG headers and any PNG.
const _headerBytes = 64 * 1024;

/// The pixel size stored in the header of the JPEG or PNG at [path], without decoding it; null when unreadable.
PixelSize? readPixelSize(String path) {
  final Uint8List bytes;
  try {
    final file = File(path).openSync();
    try {
      bytes = file.readSync(_headerBytes);
    } finally {
      file.closeSync();
    }
  } on FileSystemException {
    return null;
  }
  final data = ByteData.sublistView(bytes);
  if (bytes.length >= 24 && data.getUint32(0) == 0x89504E47) {
    return PixelSize(data.getUint32(16), data.getUint32(20));
  }
  if (bytes.length < 4 || data.getUint16(0) != 0xFFD8) return null;
  var at = 2;
  while (at + 9 <= bytes.length && bytes[at] == 0xFF) {
    final marker = bytes[at + 1];
    if (_isFrame(marker)) {
      return PixelSize(data.getUint16(at + 7), data.getUint16(at + 5));
    }
    at += 2 + data.getUint16(at + 2);
  }
  return null;
}

/// Start-of-frame markers, which carry the size; C4, C8 and CC share the range but are not frames.
bool _isFrame(int marker) =>
    marker >= 0xC0 &&
    marker <= 0xCF &&
    marker != 0xC4 &&
    marker != 0xC8 &&
    marker != 0xCC;
