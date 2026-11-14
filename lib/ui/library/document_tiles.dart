import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/model/scan_document.dart';
import '../theme/tokens.dart';
import '../widgets/large_text.dart';
import '../widgets/tap_surface.dart';
import '../workspace/preview_cache.dart';
import 'page_thumbnail.dart';
import 'relative_date.dart';

/// Called with the document a card or tile stands for.
typedef DocumentAction = void Function(ScanDocument document);

String _pages(int n) => n == 1 ? '1 page' : '$n pages';

String _capitalized(String s) => s[0].toUpperCase() + s.substring(1);

/// The card that reopens the most recently updated draft.
class ContinueCard extends StatelessWidget {
  const ContinueCard({
    super.key,
    required this.document,
    required this.now,
    required this.onOpen,
    required this.onActions,
    this.previews,
  });

  final ScanDocument document;
  final DateTime now;
  final DocumentAction onOpen;
  final DocumentAction onActions;

  /// Renders the first page with its filter when set.
  final PreviewCache? previews;

  @override
  Widget build(BuildContext context) {
    final date = relativeDate(document.updatedAt, now);
    final pages = _pages(document.pages.length);
    final text = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: AppSpace.s4,
      children: [
        Text(
          'Continue your draft',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: AppType.captionStrong.copyWith(color: AppColors.accent),
        ),
        Text(
          document.name,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: AppType.title.copyWith(color: AppColors.ink),
        ),
        Text(
          'Draft · $pages · $date',
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: AppType.bodySmall.copyWith(color: AppColors.inkMuted),
        ),
      ],
    );
    return _DocumentButton(
      label: 'Continue your draft, ${document.name}, $pages, $date',
      decoration: const BoxDecoration(
        color: AppColors.surface,
        borderRadius: AppRadius.r24,
        boxShadow: AppShadows.raised,
      ),
      onTap: () => onOpen(document),
      onLongPress: () => onActions(document),
      child: Padding(
        padding: const EdgeInsets.all(AppSpace.s16),
        child: stackRows(context)
            ? Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: AppSpace.s16,
                children: [_PageStack(document, previews), text],
              )
            : Row(
                spacing: AppSpace.s16,
                children: [
                  _PageStack(document, previews),
                  Expanded(child: text),
                  const SizedBox.square(
                    dimension: 48,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: AppColors.accentTint,
                        borderRadius: AppRadius.r16,
                      ),
                      child: Icon(Icons.arrow_forward, color: AppColors.accent),
                    ),
                  ),
                ],
              ),
      ),
    );
  }
}

/// The first page in front of a tilted blank sheet, on an accent tint.
class _PageStack extends StatelessWidget {
  const _PageStack(this.document, this.previews);

  final ScanDocument document;
  final PreviewCache? previews;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 88,
      height: 104,
      child: DecoratedBox(
        decoration: const BoxDecoration(
          color: AppColors.accentTint,
          borderRadius: AppRadius.r16,
        ),
        child: Stack(
          children: [
            Positioned(
              left: 28,
              top: 12,
              width: 48,
              height: 64,
              child: Transform.rotate(
                angle: 8 * math.pi / 180,
                child: const DecoratedBox(
                  decoration: BoxDecoration(
                    color: AppColors.surface,
                    boxShadow: AppShadows.card,
                  ),
                ),
              ),
            ),
            Positioned(
              left: 16,
              top: 20,
              width: 52,
              height: 68,
              child: PageThumbnail(
                page: document.pages.firstOrNull,
                previews: previews,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// One document in the Recent grid: its first page, name, date and page count.
class DocumentTile extends StatelessWidget {
  const DocumentTile({
    super.key,
    required this.document,
    required this.now,
    required this.onOpen,
    required this.onActions,
    this.previews,
  });

  final ScanDocument document;
  final DateTime now;
  final DocumentAction onOpen;
  final DocumentAction onActions;

  /// Renders the first page with its filter when set.
  final PreviewCache? previews;

  @override
  Widget build(BuildContext context) {
    final date = relativeDate(document.updatedAt, now);
    final pages = _pages(document.pages.length);
    return _DocumentButton(
      label: '${document.name}, $pages, $date',
      onTap: () => onOpen(document),
      onLongPress: () => onActions(document),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            height: 136,
            child: DecoratedBox(
              decoration: const BoxDecoration(
                color: AppColors.surface,
                borderRadius: AppRadius.r16,
                boxShadow: AppShadows.card,
              ),
              child: Padding(
                padding: const EdgeInsets.all(AppSpace.s16),
                child: PageThumbnail(
                  page: document.pages.firstOrNull,
                  previews: previews,
                ),
              ),
            ),
          ),
          const SizedBox(height: AppSpace.s8),
          Text(
            document.name,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: AppType.label.copyWith(color: AppColors.ink),
          ),
          const SizedBox(height: AppSpace.s4),
          Text(
            '${_capitalized(date)} · $pages',
            maxLines: 3,
            overflow: TextOverflow.ellipsis,
            style: AppType.caption.copyWith(color: AppColors.inkMuted),
          ),
        ],
      ),
    );
  }
}

/// A document's tap target, read by screen readers as [label] alone.
class _DocumentButton extends StatelessWidget {
  const _DocumentButton({
    required this.label,
    required this.onTap,
    required this.onLongPress,
    required this.child,
    this.decoration = const BoxDecoration(borderRadius: AppRadius.r16),
  });

  final String label;
  final VoidCallback onTap;
  final VoidCallback onLongPress;
  final BoxDecoration decoration;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return MergeSemantics(
      child: Semantics(
        onLongPressHint: 'Rename or delete',
        child: TapSurface(
          decoration: decoration,
          onPressed: onTap,
          onLongPress: onLongPress,
          semanticLabel: label,
          excludeSemantics: true,
          child: child,
        ),
      ),
    );
  }
}

/// A section title with its document count.
class SectionHeader extends StatelessWidget {
  const SectionHeader({super.key, required this.title, required this.count});

  final String title;
  final int count;

  @override
  Widget build(BuildContext context) {
    final heading = Text(
      title,
      style: AppType.title.copyWith(color: AppColors.ink),
    );
    final total = Text(
      count == 1 ? '1 document' : '$count documents',
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: AppType.bodySmall.copyWith(color: AppColors.inkMuted),
    );
    if (stackRows(context)) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: AppSpace.s4,
        children: [heading, total],
      );
    }
    return Row(
      crossAxisAlignment: CrossAxisAlignment.baseline,
      textBaseline: TextBaseline.alphabetic,
      spacing: AppSpace.s16,
      children: [
        Expanded(child: heading),
        Flexible(child: total),
      ],
    );
  }
}

/// Documents three to a row, two when text is large for the screen; rows grow with their text.
class DocumentGrid extends StatelessWidget {
  const DocumentGrid({
    super.key,
    required this.documents,
    required this.now,
    required this.onOpen,
    required this.onActions,
    this.previews,
  });

  final List<ScanDocument> documents;
  final DateTime now;
  final DocumentAction onOpen;
  final DocumentAction onActions;

  /// Renders the first page with its filter when set.
  final PreviewCache? previews;

  @override
  Widget build(BuildContext context) {
    return SliverLayoutBuilder(
      builder: (context, box) {
        // Below 70 px of unscaled text per card, "Pharmacy" breaks mid-word.
        final columns = gridColumns(context, box.crossAxisExtent, minCell: 70);
        return SliverList.separated(
          itemCount: (documents.length / columns).ceil(),
          separatorBuilder: (_, _) => const SizedBox(height: AppSpace.s12),
          itemBuilder: (context, row) => Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: AppSpace.s12,
            children: [
              for (var i = row * columns; i < (row + 1) * columns; i++)
                Expanded(
                  child: i < documents.length
                      ? DocumentTile(
                          document: documents[i],
                          now: now,
                          onOpen: onOpen,
                          onActions: onActions,
                          previews: previews,
                        )
                      : const SizedBox.shrink(),
                ),
            ],
          ),
        );
      },
    );
  }
}
