import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';

class PhotoImportError implements Exception {
  const PhotoImportError(this.code);

  final String code;

  @override
  String toString() => 'PhotoImportError($code)';
}

/// Picks one photo; throws [PhotoImportError].
abstract interface class PhotoImporter {
  /// The picked photo's path, or null when the user cancels.
  Future<String?> pickPhoto();
}

/// [PhotoImporter] backed by `image_picker`, which opens the Android Photo Picker on Android 13+ and needs no storage permission.
class GalleryPhotoImporter implements PhotoImporter {
  @override
  Future<String?> pickPhoto() async {
    try {
      return (await ImagePicker().pickImage(source: ImageSource.gallery))?.path;
    } on PlatformException catch (e) {
      throw PhotoImportError(e.code);
    }
  }
}
