import 'package:flutter/material.dart';

import '../theme/tokens.dart';
import '../widgets/square_icon_button.dart';

/// The "Your scans" title with the optional settings button, and the search field below when given.
class LibraryHeader extends StatelessWidget {
  const LibraryHeader({
    super.key,
    required this.onSettings,
    required this.search,
    this.typing = false,
  });

  /// Shows the settings button when set.
  final VoidCallback? onSettings;
  final Widget? search;

  /// Hides the title row while the keyboard is up, leaving room for results.
  final bool typing;

  @override
  Widget build(BuildContext context) {
    final onSettings = this.onSettings;
    final search = this.search;
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpace.s24,
        AppSpace.s32,
        AppSpace.s24,
        0,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: AppSpace.s16,
        children: [
          if (!typing)
            Row(
              spacing: AppSpace.s16,
              children: [
                Expanded(
                  child: Semantics(
                    header: true,
                    child: Text(
                      'Your scans',
                      style: AppType.display.copyWith(color: AppColors.ink),
                    ),
                  ),
                ),
                if (onSettings != null)
                  SquareIconButton(
                    icon: Icons.tune,
                    semanticLabel: 'Settings',
                    onPressed: onSettings,
                  ),
              ],
            ),
          ?search,
        ],
      ),
    );
  }
}

/// The search-by-name field.
class LibrarySearchField extends StatelessWidget {
  const LibrarySearchField({
    super.key,
    required this.controller,
    required this.focusNode,
  });

  final TextEditingController controller;
  final FocusNode focusNode;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: const BoxDecoration(
        color: AppColors.surface,
        borderRadius: AppRadius.r16,
        boxShadow: AppShadows.card,
      ),
      child: ValueListenableBuilder(
        valueListenable: controller,
        builder: (context, value, _) => TextField(
          controller: controller,
          focusNode: focusNode,
          textInputAction: TextInputAction.search,
          style: AppType.body.copyWith(color: AppColors.ink),
          decoration: InputDecoration(
            // An empty-only hint, so its second line at large text never holds a typed query's height.
            hintText: value.text.isEmpty ? 'Search by name' : null,
            hintMaxLines: 2,
            hintStyle: AppType.body.copyWith(color: AppColors.inkMuted),
            prefixIcon: const Icon(Icons.search, color: AppColors.inkMuted),
            border: InputBorder.none,
            filled: false,
            contentPadding: const EdgeInsets.symmetric(vertical: AppSpace.s12),
          ),
        ),
      ),
    );
  }
}
