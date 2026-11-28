import 'package:flutter/material.dart';

import '../../core/model/page_size.dart';
import '../../core/model/page_size_choice.dart';
import '../theme/tokens.dart';
import '../widgets/chip_selector.dart';
import '../widgets/custom_page_size_dialog.dart';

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
    final size = await showCustomPageSizeDialog(context, initial: initial);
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
