import 'package:flutter/material.dart';

import '../../core/model/scan_document.dart';
import '../theme/tokens.dart';
import '../widgets/square_icon_button.dart';
import '../widgets/status_pill.dart';

/// Back button, the document name, its page count and save time, and its status.
class WorkspaceHeader extends StatelessWidget {
  const WorkspaceHeader({
    super.key,
    required this.document,
    required this.pageCount,
    required this.onBack,
  });

  final ScanDocument document;
  final int pageCount;
  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) {
    final finished = document.status == DocumentStatus.finished;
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
          Expanded(child: _title()),
          StatusPill(label: finished ? 'Finished' : 'Draft'),
        ],
      ),
    );
  }

  Widget _title() {
    final saved = savedAgo(document.updatedAt, DateTime.now());
    return ConstrainedBox(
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
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppType.title.copyWith(color: AppColors.ink),
                ),
              ),
            ],
          ),
          Text(
            '${counted(pageCount, 'page')} · $saved',
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: AppType.caption.copyWith(color: AppColors.inkMuted),
          ),
        ],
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
