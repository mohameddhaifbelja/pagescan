import 'package:flutter/material.dart';

import 'app/app_services.dart';
import 'app/startup.dart';
import 'ui/camera/photo_importer.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  installErrorReporting();
  registerFontLicence();
  useAndroidPhotoPicker();
  runApp(await startApp(AppServices.open));
}
