import 'package:flutter/material.dart';

import '../theme/tokens.dart';
import '../widgets/buttons.dart';

/// What a document without pages shows: an invitation to scan the first one.
class EmptyWorkspace extends StatelessWidget {
  const EmptyWorkspace({super.key, required this.onAdd});

  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(AppSpace.s24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          spacing: AppSpace.s16,
          children: [
            const DecoratedBox(
              decoration: BoxDecoration(
                color: AppColors.accentTint,
                shape: BoxShape.circle,
              ),
              child: SizedBox.square(
                dimension: 96,
                child: Icon(
                  Icons.document_scanner_outlined,
                  size: 40,
                  color: AppColors.accent,
                ),
              ),
            ),
            Text(
              'No pages yet',
              textAlign: TextAlign.center,
              style: AppType.title.copyWith(color: AppColors.ink),
            ),
            Text(
              'Scan the first page of this document. '
              'Add as many pages as it needs, then review and export.',
              textAlign: TextAlign.center,
              style: AppType.bodySmall.copyWith(color: AppColors.inkBody),
            ),
            PrimaryButton(
              label: 'Scan a page',
              icon: Icons.photo_camera_outlined,
              onPressed: onAdd,
            ),
          ],
        ),
      ),
    );
  }
}
