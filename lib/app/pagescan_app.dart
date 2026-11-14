import 'package:flutter/material.dart';

import '../ui/theme/app_theme.dart';
import 'app_coordinator.dart';
import 'system_bars.dart';

class PagescanApp extends StatelessWidget {
  const PagescanApp({
    super.key,
    required this.coordinator,
    this.navigatorObservers = const [],
  });

  final AppCoordinator coordinator;
  final List<NavigatorObserver> navigatorObservers;

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'pagescan',
    theme: AppTheme.light,
    navigatorKey: coordinator.navigatorKey,
    scaffoldMessengerKey: coordinator.messengerKey,
    navigatorObservers: navigatorObservers,
    builder: (_, child) => withBars(onLightScreen, child!),
    home: coordinator.library(),
  );
}
