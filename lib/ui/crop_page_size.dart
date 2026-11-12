import 'package:flutter/material.dart';

import '../core/model/page_size.dart';

/// A4, Letter and Custom chips; Custom asks for a size in millimetres.
class CropPageSizePicker extends StatelessWidget {
  const CropPageSizePicker({
    super.key,
    required this.value,
    required this.onChanged,
  });

  final PageSize value;
  final ValueChanged<PageSize> onChanged;

  Future<void> _pickCustom(BuildContext context) async {
    final size = await showDialog<CustomPageSize>(
      context: context,
      builder: (_) => _CustomSizeDialog(initial: value),
    );
    if (size != null) onChanged(size);
  }

  @override
  Widget build(BuildContext context) {
    final current = value;
    return Wrap(
      spacing: 8,
      children: [
        ChoiceChip(
          label: const Text('A4'),
          selected: current is A4,
          onSelected: (_) => onChanged(const A4()),
        ),
        ChoiceChip(
          label: const Text('Letter'),
          selected: current is Letter,
          onSelected: (_) => onChanged(const Letter()),
        ),
        ChoiceChip(
          label: Text(
            current is CustomPageSize
                ? 'Custom ${_mm(current.widthMm)} × ${_mm(current.heightMm)} mm'
                : 'Custom',
          ),
          selected: current is CustomPageSize,
          onSelected: (_) => _pickCustom(context),
        ),
      ],
    );
  }
}

String _mm(double v) =>
    v == v.roundToDouble() ? v.toInt().toString() : v.toString();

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
