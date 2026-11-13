import 'package:flutter/material.dart';

import '../../core/model/page_size.dart';
import '../../core/model/page_size_choice.dart';
import '../theme/tokens.dart';
import '../widgets/tap_surface.dart';

enum _Option { auto, a4, letter, custom }

/// The current page size with a chevron; a tap opens a sheet of choices, and Custom asks for millimetres.
class PageSizeField extends StatelessWidget {
  const PageSizeField({
    super.key,
    required this.value,
    required this.onChanged,
  });

  final PageSizeChoice value;

  /// Called only with a choice different from [value]; null disables the field.
  final ValueChanged<PageSizeChoice>? onChanged;

  Future<void> _pick(
    BuildContext context,
    ValueChanged<PageSizeChoice> onChanged,
  ) async {
    final option = await showModalBottomSheet<_Option>(
      context: context,
      backgroundColor: AppColors.surface,
      isScrollControlled: true,
      builder: (_) => _Sheet(current: _optionOf(value)),
    );
    if (option == null || !context.mounted) return;
    final picked = switch (option) {
      _Option.auto => const AutoPageSize(),
      _Option.a4 => const FixedPageSize(A4()),
      _Option.letter => const FixedPageSize(Letter()),
      _Option.custom => await showDialog<PageSizeChoice>(
        context: context,
        builder: (_) => _CustomSizeDialog(initial: value),
      ),
    };
    if (picked != null && picked != value) onChanged(picked);
  }

  @override
  Widget build(BuildContext context) {
    final change = onChanged;
    return SizedBox(
      height: 48,
      child: TapSurface(
        decoration: const BoxDecoration(
          color: AppColors.ground,
          borderRadius: AppRadius.r12,
        ),
        semanticLabel: 'Page size',
        onPressed: change == null ? null : () => _pick(context, change),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: AppSpace.s16),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  switch (value) {
                    FixedPageSize(size: final CustomPageSize s) =>
                      '${s.widthMm.round()} × ${s.heightMm.round()}',
                    _ => _labels[_optionOf(value)]!,
                  },
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppType.label.copyWith(color: AppColors.ink),
                ),
              ),
              const Icon(Icons.expand_more, size: 16, color: AppColors.ink),
            ],
          ),
        ),
      ),
    );
  }
}

const _labels = {
  _Option.auto: 'Auto',
  _Option.a4: 'A4',
  _Option.letter: 'Letter',
  _Option.custom: 'Custom',
};

const _hints = {
  _Option.auto: 'Each page keeps its own shape',
  _Option.a4: '210 × 297 mm',
  _Option.letter: '216 × 279 mm',
  _Option.custom: 'Your own width and height',
};

_Option _optionOf(PageSizeChoice choice) => switch (choice) {
  AutoPageSize() => _Option.auto,
  FixedPageSize(size: A4()) => _Option.a4,
  FixedPageSize(size: Letter()) => _Option.letter,
  FixedPageSize(size: CustomPageSize()) => _Option.custom,
};

class _Sheet extends StatelessWidget {
  const _Sheet({required this.current});

  final _Option current;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(AppSpace.s16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.all(AppSpace.s8),
              child: Text(
                'Page size',
                style: AppType.title.copyWith(color: AppColors.ink),
              ),
            ),
            for (final option in _Option.values)
              ListTile(
                title: Text(
                  _labels[option]!,
                  style: AppType.label.copyWith(color: AppColors.ink),
                ),
                subtitle: Text(
                  _hints[option]!,
                  style: AppType.caption.copyWith(color: AppColors.inkMuted),
                ),
                trailing: option == current
                    ? const Icon(Icons.check, color: AppColors.accent)
                    : null,
                selected: option == current,
                onTap: () => Navigator.pop(context, option),
              ),
          ],
        ),
      ),
    );
  }
}

class _CustomSizeDialog extends StatefulWidget {
  const _CustomSizeDialog({required this.initial});

  final PageSizeChoice initial;

  @override
  State<_CustomSizeDialog> createState() => _CustomSizeDialogState();
}

class _CustomSizeDialogState extends State<_CustomSizeDialog> {
  late final TextEditingController _width;
  late final TextEditingController _height;

  @override
  void initState() {
    super.initState();
    final size = switch (widget.initial) {
      FixedPageSize(size: final CustomPageSize s) => s,
      _ => const A4(),
    };
    _width = TextEditingController(text: _mm(size.widthMm));
    _height = TextEditingController(text: _mm(size.heightMm));
  }

  @override
  void dispose() {
    _width.dispose();
    _height.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final w = _parseMm(_width.text);
    final h = _parseMm(_height.text);
    return AlertDialog(
      title: Text(
        'Custom size',
        style: AppType.title.copyWith(color: AppColors.ink),
      ),
      content: Row(
        spacing: AppSpace.s12,
        children: [
          Expanded(child: _field(_width, 'Width (mm)')),
          Expanded(child: _field(_height, 'Height (mm)')),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        TextButton(
          onPressed: w == null || h == null
              ? null
              : () =>
                    Navigator.pop(context, FixedPageSize(CustomPageSize(w, h))),
          child: const Text('Use size'),
        ),
      ],
    );
  }

  Widget _field(TextEditingController controller, String label) => TextField(
    controller: controller,
    keyboardType: const TextInputType.numberWithOptions(decimal: true),
    decoration: InputDecoration(labelText: label),
    onChanged: (_) => setState(() {}),
  );
}

String _mm(double v) =>
    v == v.roundToDouble() ? v.toInt().toString() : v.toString();

/// Millimetres between 1 and 1000, accepting a decimal comma.
double? _parseMm(String text) {
  final v = double.tryParse(text.trim().replaceAll(',', '.'));
  return v != null && v >= 1 && v <= 1000 ? v : null;
}
