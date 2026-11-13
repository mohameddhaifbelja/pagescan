import 'package:flutter/material.dart';

import '../widgets/buttons.dart';

/// The primary button with a trailing arrow; kept until workspace_screen.dart builds [PrimaryButton] itself.
class ArrowButton extends StatelessWidget {
  const ArrowButton({super.key, required this.label, required this.onPressed});

  final String label;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) => PrimaryButton(
    label: label,
    trailingIcon: Icons.arrow_forward,
    onPressed: onPressed,
  );
}
