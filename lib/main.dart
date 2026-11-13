import 'package:flutter/material.dart';

import 'app/app_coordinator.dart';
import 'app/app_services.dart';
import 'app/pagescan_app.dart';
import 'app/startup.dart';
import 'ui/camera/photo_importer.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  installErrorReporting();
  registerFontLicence();
  useAndroidPhotoPicker();
  final services = await AppServices.open();
  runApp(PagescanApp(coordinator: AppCoordinator(services)));
}
