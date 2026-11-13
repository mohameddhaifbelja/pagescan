import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../theme/tokens.dart';
import '../widgets/buttons.dart';
import 'page_thumbnail.dart';

/// The first-launch screen body: an illustration, how scanning works, and the scan and import actions.
class EmptyLibrary extends StatelessWidget {
  const EmptyLibrary({super.key, required this.onScan, required this.onImport});

  final VoidCallback onScan;
  final VoidCallback onImport;

  /// Below this height the actions scroll with the welcome instead of squeezing it to nothing, as when the keyboard is up.
  static const _pinnedActionsMinHeight = 360.0;

  @override
  Widget build(BuildContext context) {
    final actions = Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpace.s24,
        AppSpace.s16,
        AppSpace.s24,
        AppSpace.s16,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: AppSpace.s12,
        children: [
          PrimaryButton(
            label: 'Scan a page',
            icon: Icons.document_scanner_outlined,
            onPressed: onScan,
          ),
          TextButton(
            style: TextButton.styleFrom(
              foregroundColor: AppColors.accent,
              textStyle: AppType.title,
              minimumSize: const Size.fromHeight(48),
            ),
            onPressed: onImport,
            child: const Text(
              'Or import a photo from your gallery',
              textAlign: TextAlign.center,
            ),
          ),
        ],
      ),
    );
    const welcome = Padding(
      padding: EdgeInsets.all(AppSpace.s24),
      child: Center(child: _Welcome()),
    );
    return LayoutBuilder(
      builder: (context, box) {
        if (box.maxHeight < _pinnedActionsMinHeight) {
          return SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [welcome, actions],
            ),
          );
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              child: LayoutBuilder(
                builder: (context, box) => SingleChildScrollView(
                  child: ConstrainedBox(
                    constraints: BoxConstraints(minHeight: box.maxHeight),
                    child: welcome,
                  ),
                ),
              ),
            ),
            actions,
          ],
        );
      },
    );
  }
}

class _Welcome extends StatelessWidget {
  const _Welcome();

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      spacing: AppSpace.s32,
      children: [
        const ExcludeSemantics(child: _Illustration()),
        Column(
          spacing: AppSpace.s8,
          children: [
            Text(
              'Scan your first page',
              textAlign: TextAlign.center,
              style: AppType.display.copyWith(color: AppColors.ink),
            ),
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 296),
              child: Text(
                'Point the camera at any paper. The edges are found for you, '
                'and the page comes out flat and ready to share.',
                textAlign: TextAlign.center,
                style: AppType.body.copyWith(color: AppColors.inkBody),
              ),
            ),
          ],
        ),
        const Wrap(
          alignment: WrapAlignment.center,
          spacing: AppSpace.s8,
          runSpacing: AppSpace.s8,
          children: [
            _StepPill('1 Shoot'),
            _StepPill('2 Adjust'),
            _StepPill('3 Share as PDF'),
          ],
        ),
      ],
    );
  }
}

class _StepPill extends StatelessWidget {
  const _StepPill(this.label);

  final String label;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: const BoxDecoration(
        color: AppColors.surface,
        borderRadius: AppRadius.r16,
        boxShadow: AppShadows.card,
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 32),
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpace.s12,
            vertical: AppSpace.s4,
          ),
          child: Center(
            widthFactor: 1,
            heightFactor: 1,
            child: Text(
              label,
              style: AppType.captionStrong.copyWith(color: AppColors.ink),
            ),
          ),
        ),
      ),
    );
  }
}

class _Illustration extends StatelessWidget {
  const _Illustration();

  @override
  Widget build(BuildContext context) {
    return SizedBox.square(
      dimension: 200,
      child: Stack(
        children: [
          const Positioned.fill(
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: AppColors.accentTint,
                shape: BoxShape.circle,
              ),
            ),
          ),
          Positioned(
            left: 56,
            top: 36,
            width: 88,
            height: 120,
            child: Transform.rotate(
              angle: -6 * math.pi / 180,
              child: RuledPaper(
                margin: const EdgeInsets.symmetric(
                  horizontal: AppSpace.s12,
                  vertical: 20,
                ),
                decoration: BoxDecoration(
                  color: AppColors.surface,
                  borderRadius: BorderRadius.circular(4),
                  boxShadow: [
                    BoxShadow(
                      color: AppColors.accent.withValues(alpha: 0.24),
                      offset: const Offset(0, 16),
                      blurRadius: 32,
                    ),
                  ],
                ),
              ),
            ),
          ),
          Positioned(
            left: 32,
            top: 16,
            child: CustomPaint(
              size: const Size(136, 168),
              painter: _CornerBrackets(),
            ),
          ),
        ],
      ),
    );
  }
}

/// The four rounded corner marks of a viewfinder.
class _CornerBrackets extends CustomPainter {
  static const _arm = 24.0;
  static const _radius = 8.0;
  static final _pen = Paint()
    ..color = AppColors.accent
    ..style = PaintingStyle.stroke
    ..strokeWidth = 4
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round;

  @override
  void paint(Canvas canvas, Size size) {
    final r = Rect.fromLTRB(4, 4, size.width - 4, size.height - 4);
    _bracket(canvas, r.topLeft, 1, 1);
    _bracket(canvas, r.topRight, -1, 1);
    _bracket(canvas, r.bottomRight, -1, -1);
    _bracket(canvas, r.bottomLeft, 1, -1);
  }

  /// Draws the mark at [corner] whose arms point along [dx] and [dy].
  void _bracket(Canvas canvas, Offset corner, double dx, double dy) {
    final path = Path()
      ..moveTo(corner.dx, corner.dy + dy * _arm)
      ..lineTo(corner.dx, corner.dy + dy * _radius)
      ..arcToPoint(
        Offset(corner.dx + dx * _radius, corner.dy),
        radius: const Radius.circular(_radius),
        clockwise: dx * dy > 0,
      )
      ..lineTo(corner.dx + dx * _arm, corner.dy);
    canvas.drawPath(path, _pen);
  }

  @override
  bool shouldRepaint(_CornerBrackets old) => false;
}
