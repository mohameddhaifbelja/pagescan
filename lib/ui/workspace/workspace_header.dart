import 'package:flutter/material.dart';

import '../../core/model/scan_document.dart';
import '../theme/tokens.dart';
import '../widgets/square_icon_button.dart';
import '../widgets/status_pill.dart';
import '../widgets/tap_surface.dart';
import 'large_text.dart';

/// Back button, the document name to tap for renaming, its page count and save time, and its status.
class WorkspaceHeader extends StatelessWidget {
  const WorkspaceHeader({
    super.key,
    required this.document,
    required this.pageCount,
    required this.onBack,
    required this.onRename,
  });

  final ScanDocument document;
  final int pageCount;
  final VoidCallback onBack;
  final VoidCallback onRename;

  @override
  Widget build(BuildContext context) {
    final large = isLargeText(context);
    final pill = StatusPill(
      label: document.status == DocumentStatus.finished ? 'Finished' : 'Draft',
    );
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpace.s16,
        AppSpace.s16,
        AppSpace.s16,
        AppSpace.s24,
      ),
      child: Row(
        spacing: AppSpace.s12,
        children: [
          SquareIconButton(
            icon: Icons.chevron_left,
            semanticLabel: 'Back to library',
            onPressed: onBack,
          ),
          Expanded(child: _title(large, large ? pill : null)),
          if (!large) pill,
        ],
      ),
    );
  }

  /// The name and save line, with [pill] under them when large text leaves no room beside.
  Widget _title(bool large, Widget? pill) {
    final saved = savedAgo(document.updatedAt, DateTime.now());
    return TapSurface(
      decoration: const BoxDecoration(borderRadius: AppRadius.r12),
      semanticLabel: 'Rename document',
      onPressed: onRename,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 48),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: AppSpace.s4,
          children: [
            Row(
              spacing: AppSpace.s8,
              children: [
                Flexible(
                  child: Text(
                    document.name,
                    maxLines: large ? 2 : 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppType.title.copyWith(color: AppColors.ink),
                  ),
                ),
                const Icon(Icons.edit_outlined, size: 16, color: AppColors.ink),
              ],
            ),
            Text(
              '${counted(pageCount, 'page')} · $saved',
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: AppType.caption.copyWith(color: AppColors.inkMuted),
            ),
            ?pill,
          ],
        ),
      ),
    );
  }
}

/// When the document was last saved, relative to [now], in words.
String savedAgo(DateTime saved, DateTime now) {
  final age = now.difference(saved);
  if (age.inMinutes < 1) return 'saved a moment ago';
  if (age.inHours < 1) return 'saved ${age.inMinutes} min ago';
  if (age.inDays < 1) return 'saved ${counted(age.inHours, 'hour')} ago';
  return 'saved ${counted(age.inDays, 'day')} ago';
}

/// [n] followed by [unit], plural unless [n] is 1.
String counted(int n, String unit) => '$n $unit${n == 1 ? '' : 's'}';
