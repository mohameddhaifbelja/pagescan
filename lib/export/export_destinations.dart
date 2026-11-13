import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';

import 'document_exporter.dart';
import 'export_exception.dart';

/// Hands exported files to another app.
abstract interface class FileSharer {
  /// False when the user closed the sheet without picking an app.
  Future<bool> share(ExportedFiles files);
}

/// Copies exported files into the phone's public Downloads folder.
abstract interface class DownloadsSaver {
  Future<void> save(ExportedFiles files);
}

/// The Android share sheet, with every file at once.
class SheetFileSharer implements FileSharer {
  SheetFileSharer([SharePlus? sharePlus])
    : _sharePlus = sharePlus ?? SharePlus.instance;

  final SharePlus _sharePlus;

  @override
  Future<bool> share(ExportedFiles files) async {
    final mimeType = _mimeType(files.format);
    try {
      final result = await _sharePlus.share(
        ShareParams(
          files: [for (final p in files.paths) XFile(p, mimeType: mimeType)],
        ),
      );
      return result.status != ShareResultStatus.dismissed;
    } on PlatformException {
      throw const ShareFailedException();
    }
  }
}

/// The channel MainActivity answers with MediaStore.Downloads.
const downloadsChannel = MethodChannel('pagescan/downloads');

/// Saves through [downloadsChannel]; needs Android 10 or newer and no permission.
class MediaStoreDownloadsSaver implements DownloadsSaver {
  const MediaStoreDownloadsSaver();

  @override
  Future<void> save(ExportedFiles files) async {
    for (final (saved, path) in files.paths.indexed) {
      try {
        await downloadsChannel.invokeMethod<void>('save', {
          'path': path,
          'name': path.split('/').last,
          'mimeType': _mimeType(files.format),
        });
      } on PlatformException catch (e) {
        final why = e.message ?? '';
        debugPrint(
          'Save to Downloads failed (${e.code}): '
          '${why.length > 100 ? why.substring(0, 100) : why}',
        );
        throw SaveToDownloadsException(switch ((e.code, saved)) {
          ('unsupported', _) =>
            'Saving to Downloads needs Android 10 or newer. Use Share instead.',
          (_, 0) =>
            'Could not save to Downloads. Check there is free space and try again.',
          _ =>
            'Saved $saved of ${files.paths.length} pages to Downloads. Check there is free space and try again.',
        });
      }
    }
  }
}

String _mimeType(ExportFormat format) => switch (format) {
  ExportFormat.pdf => 'application/pdf',
  ExportFormat.images => 'image/jpeg',
};
