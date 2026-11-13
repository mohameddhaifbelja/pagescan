import 'package:flutter_test/flutter_test.dart';
import 'package:image_picker_android/image_picker_android.dart';
import 'package:image_picker_platform_interface/image_picker_platform_interface.dart';
import 'package:pagescan/ui/camera/photo_importer.dart';

void main() {
  test('startup switches Android picks to the system Photo Picker', () {
    final android = ImagePickerAndroid();
    ImagePickerPlatform.instance = android;

    useAndroidPhotoPicker();

    expect(android.useAndroidPhotoPicker, isTrue);
  });
}
