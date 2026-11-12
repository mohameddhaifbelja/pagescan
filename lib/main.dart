import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';

import 'export/pdf_export_service.dart';
import 'imaging/corner_detector_impl.dart';
import 'imaging/image_page_warper.dart';
import 'scan_flow.dart';
import 'session/scan_session.dart';
import 'ui/capture_camera.dart';
import 'ui/scan_flow_view.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final flow = ScanFlow(
    session: ScanSession(),
    detector: const ImageCornerDetector(),
    warper: const ImagePageWarper(),
    newCamera: PluginCaptureCamera.new,
    storageDirectory: getApplicationSupportDirectory,
  );
  // The document lives only in memory, so files from an earlier run are orphans.
  await flow.deleteLeftovers();
  runApp(PagescanApp(flow: flow, exportService: PdfExportService.platform()));
}

class PagescanApp extends StatelessWidget {
  const PagescanApp({
    super.key,
    required this.flow,
    required this.exportService,
  });

  final ScanFlow flow;
  final PdfExportService exportService;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'pagescan',
      theme: ThemeData(colorSchemeSeed: Colors.indigo),
      home: ScanFlowView(flow: flow, exportService: exportService),
    );
  }
}
