import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:image_picker_android/image_picker_android.dart';
import 'package:image_picker_platform_interface/image_picker_platform_interface.dart';

/// Call once at startup: Android gallery picks then use the system Photo Picker, which needs no storage permission.
void useAndroidPhotoPicker() {
  final platform = ImagePickerPlatform.instance;
  if (platform is ImagePickerAndroid) platform.useAndroidPhotoPicker = true;
}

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

/// [PhotoImporter] backed by `image_picker`; the Photo Picker only after [useAndroidPhotoPicker].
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
