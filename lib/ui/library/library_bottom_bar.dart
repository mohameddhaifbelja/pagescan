import 'package:flutter/material.dart';

import '../theme/tokens.dart';
import '../widgets/buttons.dart';
import '../widgets/large_text.dart';

/// Import beside Scan a page; stacked full width when large text would truncate them.
class LibraryBottomBar extends StatelessWidget {
  const LibraryBottomBar({
    super.key,
    required this.onScan,
    required this.onImport,
  });

  final VoidCallback onScan;
  final VoidCallback onImport;

  @override
  Widget build(BuildContext context) {
    final import = TintButton(
      label: 'Import',
      icon: Icons.image_outlined,
      onPressed: onImport,
    );
    final scan = PrimaryButton(
      label: 'Scan a page',
      icon: Icons.document_scanner_outlined,
      onPressed: onScan,
    );
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpace.s24,
        AppSpace.s16,
        AppSpace.s24,
        AppSpace.s16,
      ),
      child: stackRows(context)
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: AppSpace.s12,
              children: [scan, import],
            )
          : LayoutBuilder(
              builder: (context, box) => Row(
                spacing: AppSpace.s12,
                children: [
                  ConstrainedBox(
                    constraints: BoxConstraints(
                      maxWidth: (box.maxWidth - AppSpace.s12) / 2,
                    ),
                    child: import,
                  ),
                  Expanded(child: scan),
                ],
              ),
            ),
    );
  }
}
