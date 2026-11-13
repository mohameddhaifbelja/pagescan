import 'package:flutter/material.dart';

import '../../core/model/page_size.dart';
import '../../core/model/page_size_choice.dart';
import '../theme/tokens.dart';
import '../widgets/chip_selector.dart';

enum _Kind { auto, a4, letter, custom }

/// Auto, A4, Letter and Custom chips on the dark ground; Custom asks for a size in millimetres.
class PageSizeRow extends StatelessWidget {
  const PageSizeRow({super.key, required this.value, required this.onChanged});

  final PageSizeChoice value;
  final ValueChanged<PageSizeChoice> onChanged;

  _Kind get _kind => switch (value) {
    AutoPageSize() => _Kind.auto,
    FixedPageSize(size: A4()) => _Kind.a4,
    FixedPageSize(size: Letter()) => _Kind.letter,
    FixedPageSize(size: CustomPageSize()) => _Kind.custom,
  };

  String _label(_Kind kind) => switch (kind) {
    _Kind.auto => 'Auto',
    _Kind.a4 => 'A4',
    _Kind.letter => 'Letter',
    _Kind.custom => 'Custom',
  };

  Future<void> _pickCustom(BuildContext context) async {
    final initial = switch (value) {
      FixedPageSize(:final size) => size,
      AutoPageSize() => const A4(),
    };
    final size = await showDialog<CustomPageSize>(
      context: context,
      builder: (_) => _CustomSizeDialog(initial: initial),
    );
    if (size != null) onChanged(FixedPageSize(size));
  }

  @override
  Widget build(BuildContext context) {
    final chips = ChipSelector<_Kind>(
      options: _Kind.values,
      selected: _kind,
      labelOf: _label,
      tone: AppTone.dark,
      onSelected: (kind) => switch (kind) {
        _Kind.auto => onChanged(const AutoPageSize()),
        _Kind.a4 => onChanged(const FixedPageSize(A4())),
        _Kind.letter => onChanged(const FixedPageSize(Letter())),
        _Kind.custom => _pickCustom(context),
      },
    );
    return switch (value) {
      FixedPageSize(size: CustomPageSize(:final widthMm, :final heightMm)) =>
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: AppSpace.s8,
          children: [
            chips,
            Text(
              'Custom size ${_mm(widthMm)} × ${_mm(heightMm)} mm',
              textAlign: TextAlign.center,
              style: AppType.caption.copyWith(color: AppColors.onDarkMuted),
            ),
          ],
        ),
      _ => chips,
    };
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
