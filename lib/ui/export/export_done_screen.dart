import 'dart:math' as math;
import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';

import '../../export/document_exporter.dart';
import '../theme/tokens.dart';
import '../widgets/buttons.dart';
import '../widgets/paper_lines.dart';
import '../widgets/tap_surface.dart';

/// Where the exported files went.
enum ExportDestination { shared, downloads }

/// Confirms an export: what happened, the file, and where to go next.
class ExportDoneScreen extends StatelessWidget {
  const ExportDoneScreen({
    super.key,
    required this.files,
    required this.fileName,
    required this.destination,
    required this.onShareAgain,
    required this.onScanAnother,
    required this.onBackToScans,
  });

  final ExportedFiles files;

  /// The base name the files were written under, without extension.
  final String fileName;
  final ExportDestination destination;
  final VoidCallback onShareAgain;
  final VoidCallback onScanAnother;
  final VoidCallback onBackToScans;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.ground,
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: LayoutBuilder(
                builder: (context, box) => SingleChildScrollView(
                  padding: const EdgeInsets.symmetric(horizontal: AppSpace.s24),
                  child: ConstrainedBox(
                    constraints: BoxConstraints(minHeight: box.maxHeight),
                    child: _message(),
                  ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpace.s24,
                AppSpace.s16,
                AppSpace.s24,
                AppSpace.s32,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: AppSpace.s12,
                children: [
                  PrimaryButton(
                    label: 'Scan something else',
                    onPressed: onScanAnother,
                  ),
                  ConstrainedBox(
                    constraints: const BoxConstraints(minHeight: 48),
                    child: TapSurface(
                      decoration: const BoxDecoration(
                        borderRadius: AppRadius.r16,
                      ),
                      onPressed: onBackToScans,
                      child: Padding(
                        padding: const EdgeInsets.all(AppSpace.s12),
                        child: Text(
                          'Back to your scans',
                          textAlign: TextAlign.center,
                          style: AppType.title.copyWith(color: AppColors.ink),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _message() {
    final shared = destination == ExportDestination.shared;
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      spacing: AppSpace.s32,
      children: [
        const _DoneIllustration(),
        Column(
          spacing: AppSpace.s8,
          children: [
            Semantics(
              header: true,
              child: _Headline(
                shared ? 'Shared, crisp and flat' : 'Saved to Downloads',
              ),
            ),
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 296),
              child: Text(
                shared
                    ? 'Your document is saved here too, so you can share it again any time.'
                    : 'Find it in your Downloads folder. It stays here too, so you can share it any time.',
                textAlign: TextAlign.center,
                style: AppType.body.copyWith(color: AppColors.inkBody),
              ),
            ),
          ],
        ),
        _summary(),
      ],
    );
  }

  Widget _summary() {
    final (title, detail) = switch (files.format) {
      ExportFormat.pdf => (
        '$fileName.pdf',
        '${_count(files.pageCount, 'page')} · one PDF',
      ),
      ExportFormat.images => (fileName, _count(files.paths.length, 'image')),
    };
    final about = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: AppSpace.s4,
      children: [
        Text(title, style: AppType.title.copyWith(color: AppColors.ink)),
        Text(
          detail,
          style: AppType.bodySmall.copyWith(color: AppColors.inkMuted),
        ),
      ],
    );
    final shareAgain = ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 48),
      child: TapSurface(
        decoration: const BoxDecoration(
          color: AppColors.accentTint,
          borderRadius: AppRadius.r12,
        ),
        onPressed: onShareAgain,
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpace.s16,
            vertical: AppSpace.s12,
          ),
          child: Text(
            'Share again',
            style: AppType.label.copyWith(color: AppColors.accent),
          ),
        ),
      ),
    );
    return DecoratedBox(
      decoration: const BoxDecoration(
        color: AppColors.surface,
        borderRadius: AppRadius.r24,
        boxShadow: AppShadows.card,
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpace.s24,
          vertical: AppSpace.s16,
        ),
        child: LayoutBuilder(
          builder: (context, box) =>
              MediaQuery.textScalerOf(context).scale(16) > 18 ||
                  box.maxWidth < 300
              ? Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: AppSpace.s12,
                  children: [about, shareAgain],
                )
              : Row(
                  spacing: AppSpace.s12,
                  children: [
                    Expanded(child: about),
                    shareAgain,
                  ],
                ),
        ),
      ),
    );
  }
}

String _count(int n, String noun) => '$n $noun${n == 1 ? '' : 's'}';

/// The headline, shrunk only as far as its longest word needs to stay whole on one line.
class _Headline extends StatelessWidget {
  const _Headline(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    final style = AppType.display.copyWith(color: AppColors.ink);
    final scaler = MediaQuery.textScalerOf(context);
    return LayoutBuilder(
      builder: (context, box) {
        var widest = 0.0;
        for (final word in text.split(' ')) {
          final painter = TextPainter(
            text: TextSpan(text: word, style: style),
            textDirection: TextDirection.ltr,
            textScaler: scaler,
          )..layout();
          widest = math.max(widest, painter.width);
          painter.dispose();
        }
        final fit = math.min(1.0, box.maxWidth / widest);
        return Text(
          text,
          textAlign: TextAlign.center,
          style: style.copyWith(fontSize: style.fontSize! * fit),
        );
      },
    );
  }
}

/// A page with a check badge in a soft accent glow, from the Done mockup.
class _DoneIllustration extends StatelessWidget {
  const _DoneIllustration();

  static Widget _dot(double size, Color color, {double radius = 4}) =>
      DecoratedBox(
        decoration: BoxDecoration(
          color: color,
          borderRadius: BorderRadius.circular(radius),
        ),
        child: SizedBox.square(dimension: size),
      );

  @override
  Widget build(BuildContext context) {
    return ExcludeSemantics(
      child: SizedBox.square(
        dimension: 200,
        child: Stack(
          children: [
            Positioned.fill(
              left: AppSpace.s24,
              top: AppSpace.s24,
              right: AppSpace.s24,
              bottom: AppSpace.s24,
              child: ImageFiltered(
                imageFilter: ImageFilter.blur(sigmaX: 32, sigmaY: 32),
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: AppColors.accent.withValues(alpha: 0.24),
                  ),
                ),
              ),
            ),
            Positioned(
              left: 48,
              top: AppSpace.s24,
              width: 104,
              height: 144,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: AppColors.surface,
                  borderRadius: BorderRadius.circular(AppSpace.s8),
                  boxShadow: [
                    BoxShadow(
                      color: AppColors.accent.withValues(alpha: 0.24),
                      offset: const Offset(0, 16),
                      blurRadius: 32,
                    ),
                  ],
                ),
                child: const PaperLines(),
              ),
            ),
            Positioned(
              right: AppSpace.s16,
              bottom: AppSpace.s16,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: AppColors.accent,
                  shape: BoxShape.circle,
                  boxShadow: [
                    const BoxShadow(
                      color: AppColors.ground,
                      spreadRadius: AppSpace.s8,
                    ),
                    BoxShadow(
                      color: AppColors.accent.withValues(alpha: 0.4),
                      offset: const Offset(0, 12),
                      blurRadius: 24,
                    ),
                  ],
                ),
                child: SizedBox.square(
                  dimension: 64,
                  child: ClipOval(
                    child: Stack(
                      children: [
                        Positioned.fill(
                          child: ColoredBox(
                            color: AppColors.onDark.withValues(alpha: 0.32),
                          ),
                        ),
                        const Positioned(
                          top: 1,
                          left: 0,
                          width: 64,
                          height: 64,
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              color: AppColors.accent,
                              shape: BoxShape.circle,
                            ),
                          ),
                        ),
                        const Center(
                          child: Icon(
                            Icons.check_rounded,
                            size: 32,
                            color: AppColors.onDark,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            Positioned(
              left: AppSpace.s16,
              top: AppSpace.s16,
              child: Transform.rotate(
                angle: math.pi / 4,
                child: _dot(AppSpace.s12, AppColors.accent),
              ),
            ),
            Positioned(
              right: AppSpace.s24,
              top: AppSpace.s8,
              child: _dot(AppSpace.s8, AppColors.outline),
            ),
            Positioned(
              left: AppSpace.s8,
              bottom: 48,
              child: _dot(AppSpace.s8, AppColors.outline),
            ),
          ],
        ),
      ),
    );
  }
}
