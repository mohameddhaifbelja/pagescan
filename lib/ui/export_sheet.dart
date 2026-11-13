import 'package:flutter/material.dart';

import '../export/pdf_export_exception.dart';
import '../export/pdf_export_service.dart';

/// What the user chose in the export sheet.
typedef ExportRequest = ({int jpegQuality, String fileName});

/// Shows the export sheet; completes with null when dismissed.
Future<ExportRequest?> showExportSheet(
  BuildContext context, {
  required String initialFileName,
}) => showModalBottomSheet<ExportRequest>(
  context: context,
  isScrollControlled: true,
  builder: (_) => ExportSheet(initialFileName: initialFileName),
);

class ExportSheet extends StatefulWidget {
  const ExportSheet({super.key, required this.initialFileName});

  final String initialFileName;

  @override
  State<ExportSheet> createState() => _ExportSheetState();
}

class _ExportSheetState extends State<ExportSheet> {
  late final _name = TextEditingController(text: widget.initialFileName);
  int _quality = 80;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  void _submit() {
    Navigator.pop<ExportRequest>(context, (
      jpegQuality: _quality,
      fileName: _name.text.trim(),
    ));
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(
        24,
        16,
        24,
        16 + MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Export PDF', style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 16),
          TextField(
            controller: _name,
            decoration: InputDecoration(
              labelText: 'File name',
              suffixText: '.pdf',
              helperText: _cleanedNameHint(_name.text),
            ),
            onChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: 16),
          Text('JPEG quality: $_quality'),
          Slider(
            value: _quality.toDouble(),
            min: 10,
            max: 100,
            divisions: 18,
            label: '$_quality',
            onChanged: (v) => setState(() => _quality = v.round()),
          ),
          const SizedBox(height: 8),
          FilledButton(
            onPressed: _name.text.trim().isEmpty ? null : _submit,
            child: const Text('Export'),
          ),
        ],
      ),
    );
  }
}

/// The name the PDF will get, when it differs from what was typed.
String? _cleanedNameHint(String typed) {
  try {
    final cleaned = sanitizeFileName(typed);
    return cleaned == typed.trim() ? null : 'Saved as $cleaned.pdf';
  } on InvalidFileNameException {
    return null;
  }
}
