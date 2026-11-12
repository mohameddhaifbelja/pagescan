import 'package:flutter/material.dart';

import 'session/scan_session.dart';
import 'ui/pages_screen.dart';

void main() {
  runApp(PagescanApp(session: ScanSession()));
}

class PagescanApp extends StatelessWidget {
  const PagescanApp({super.key, required this.session});

  final ScanSession session;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'pagescan',
      theme: ThemeData(colorSchemeSeed: Colors.indigo),
      // Capture lands in a later slice; until then the scan button is disabled.
      home: PagesScreen(session: session, onScan: null),
    );
  }
}
