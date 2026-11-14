import 'package:flutter/material.dart';

import '../../core/model/page_size.dart';

/// Asks for a page size in millimetres, starting from [initial]; null when cancelled.
Future<CustomPageSize?> showCustomPageSizeDialog(
  BuildContext context, {
  required PageSize initial,
}) => showDialog<CustomPageSize>(
  context: context,
  builder: (_) => _CustomSizeDialog(initial: initial),
);

String _mm(double v) =>
    v == v.roundToDouble() ? v.toInt().toString() : v.toString();

/// Millimetres between 1 and 1000, accepting a decimal comma.
double? _parseMm(String? text) {
  final v = double.tryParse(text?.trim().replaceAll(',', '.') ?? '');
  return v != null && v >= 1 && v <= 1000 ? v : null;
}

class _CustomSizeDialog extends StatefulWidget {
  const _CustomSizeDialog({required this.initial});

  final PageSize initial;

  @override
  State<_CustomSizeDialog> createState() => _CustomSizeDialogState();
}

class _CustomSizeDialogState extends State<_CustomSizeDialog> {
  final _form = GlobalKey<FormState>();
  late final _width = TextEditingController(text: _mm(widget.initial.widthMm));
  late final _height = TextEditingController(
    text: _mm(widget.initial.heightMm),
  );

  @override
  void dispose() {
    _width.dispose();
    _height.dispose();
    super.dispose();
  }

  void _submit() {
    if (!_form.currentState!.validate()) return;
    Navigator.of(
      context,
    ).pop(CustomPageSize(_parseMm(_width.text)!, _parseMm(_height.text)!));
  }

  Widget _field(String label, TextEditingController controller) =>
      TextFormField(
        key: Key('custom-${label.toLowerCase()}'),
        controller: controller,
        decoration: InputDecoration(labelText: label, suffixText: 'mm'),
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        validator: (text) =>
            _parseMm(text) == null ? 'Enter 1 to 1000 mm' : null,
      );

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      scrollable: true,
      title: const Text('Custom page size'),
      content: Form(
        key: _form,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [_field('Width', _width), _field('Height', _height)],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        TextButton(onPressed: _submit, child: const Text('OK')),
      ],
    );
  }
}
