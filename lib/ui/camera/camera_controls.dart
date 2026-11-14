import 'package:flutter/material.dart';

import '../theme/tokens.dart';
import '../widgets/buttons.dart';
import '../widgets/tap_surface.dart';
import 'scan_camera.dart';

/// Whether a capture ends the camera or adds to a stack of pages.
enum CaptureMode {
  single('One page'),
  multiple('Many pages');

  const CaptureMode(this.label);

  final String label;
}

/// The two-option track switching between one page and many pages.
class CaptureModeSwitch extends StatelessWidget {
  const CaptureModeSwitch({
    super.key,
    required this.mode,
    required this.onChanged,
  });

  final CaptureMode mode;
  final ValueChanged<CaptureMode> onChanged;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: const BoxDecoration(
        color: AppColors.onDarkSurface,
        borderRadius: AppRadius.r16,
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: AppSpace.s4),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final option in CaptureMode.values)
              Flexible(child: _segment(option)),
          ],
        ),
      ),
    );
  }

  // The vertical padding keeps the tap target 48 high around the 40 high pill; only the label shrinks to fit.
  Widget _segment(CaptureMode option) {
    final on = option == mode;
    return TapSurface(
      selected: on,
      decoration: const BoxDecoration(borderRadius: AppRadius.r16),
      onPressed: () => onChanged(option),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: AppSpace.s4),
        child: Container(
          height: 40,
          padding: const EdgeInsets.symmetric(horizontal: AppSpace.s16),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: on ? AppColors.onDark : null,
            borderRadius: AppRadius.r12,
          ),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              option.label,
              style: on
                  ? AppType.label.copyWith(color: AppColors.ink)
                  : AppType.bodySmall.copyWith(color: AppColors.onDarkMuted),
            ),
          ),
        ),
      ),
    );
  }
}

/// The 80 white shutter disc with its dark gap, white ring and blue glow.
class ShutterButton extends StatelessWidget {
  const ShutterButton({super.key, required this.onPressed, this.busy = false});

  final VoidCallback? onPressed;

  /// A shot is in flight: the shutter spins at full strength and ignores taps.
  final bool busy;

  @override
  Widget build(BuildContext context) {
    return Opacity(
      opacity: onPressed == null && !busy ? 0.48 : 1,
      child: SizedBox.square(
        dimension: 80,
        child: TapSurface(
          decoration: BoxDecoration(
            color: AppColors.onDark,
            shape: BoxShape.circle,
            boxShadow: [
              BoxShadow(
                color: AppColors.outline.withValues(alpha: 0.48),
                blurRadius: AppSpace.s32,
              ),
              const BoxShadow(color: AppColors.onDark, spreadRadius: 8),
              const BoxShadow(color: AppColors.darkGround, spreadRadius: 4),
            ],
          ),
          semanticLabel: busy ? 'Taking photo' : 'Take photo',
          onPressed: busy ? null : onPressed,
          child: busy
              ? const Padding(
                  padding: EdgeInsets.all(AppSpace.s24),
                  child: CircularProgressIndicator(color: AppColors.darkGround),
                )
              : const SizedBox.expand(),
        ),
      ),
    );
  }
}

/// The page stack ending the session, badged with the pages scanned so far.
class DoneButton extends StatelessWidget {
  const DoneButton({
    super.key,
    required this.pageCount,
    required this.onPressed,
  });

  final int pageCount;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final enabled = pageCount > 0 && onPressed != null;
    return Opacity(
      opacity: enabled ? 1 : 0.48,
      child: SizedBox.square(
        dimension: 56,
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            TapSurface(
              decoration: const BoxDecoration(
                color: AppColors.onDarkSurface,
                borderRadius: AppRadius.r16,
              ),
              semanticLabel:
                  'Done, $pageCount ${pageCount == 1 ? 'page' : 'pages'} scanned',
              onPressed: enabled ? onPressed : null,
              child: const Center(
                child: SizedBox(
                  width: 28,
                  height: 36,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: AppColors.surface,
                      borderRadius: BorderRadius.all(Radius.circular(4)),
                    ),
                  ),
                ),
              ),
            ),
            if (pageCount > 0)
              Positioned(
                top: -AppSpace.s8,
                right: -AppSpace.s8,
                child: ExcludeSemantics(child: _Badge(pageCount)),
              ),
          ],
        ),
      ),
    );
  }
}

class _Badge extends StatelessWidget {
  const _Badge(this.count);

  final int count;

  @override
  Widget build(BuildContext context) {
    return Container(
      constraints: const BoxConstraints(minWidth: 24),
      height: 24,
      padding: const EdgeInsets.symmetric(horizontal: AppSpace.s4),
      alignment: Alignment.center,
      decoration: const BoxDecoration(
        color: AppColors.accent,
        borderRadius: AppRadius.r12,
      ),
      child: Text(
        '$count',
        style: AppType.captionStrong.copyWith(color: AppColors.onDark),
      ),
    );
  }
}

/// The dark pill at the top of the viewfinder saying whether a page is held in view.
class FinderStatus extends StatelessWidget {
  const FinderStatus({super.key, required this.pageFound});

  final bool pageFound;

  @override
  Widget build(BuildContext context) {
    final dot = pageFound ? AppColors.outline : AppColors.onDarkMuted;
    return Semantics(
      liveRegion: true,
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Container(
          height: 40,
          padding: const EdgeInsets.symmetric(horizontal: AppSpace.s16),
          decoration: BoxDecoration(
            color: AppColors.darkGround.withValues(alpha: 0.8),
            borderRadius: const BorderRadius.all(Radius.circular(20)),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            spacing: AppSpace.s8,
            children: [
              Container(
                width: 8,
                height: 8,
                decoration: BoxDecoration(
                  color: dot,
                  shape: BoxShape.circle,
                  boxShadow: [
                    if (pageFound)
                      BoxShadow(color: dot, blurRadius: AppSpace.s8),
                  ],
                ),
              ),
              Text(
                pageFound ? 'Page found. Hold steady' : 'Looking for a page',
                style: AppType.label.copyWith(color: AppColors.onDark),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Why the camera is not showing, with a retry where it can help and a gallery import.
class CameraFailureView extends StatelessWidget {
  const CameraFailureView({
    super.key,
    required this.failure,
    required this.onRetry,
    required this.onImport,
  });

  final CameraFailure failure;
  final VoidCallback onRetry;
  final VoidCallback? onImport;

  String get _message => switch (failure) {
    CameraFailure.noCamera => 'No camera found on this device.',
    CameraFailure.permissionDenied =>
      'Camera access is off. Allow it when asked, or in Settings > Apps > '
          'pagescan > Permissions.',
    CameraFailure.failed => 'Could not start the camera.',
  };

  @override
  Widget build(BuildContext context) {
    final canRetry = failure != CameraFailure.noCamera;
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(AppSpace.s24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          spacing: AppSpace.s16,
          children: [
            Text(
              _message,
              textAlign: TextAlign.center,
              style: AppType.body.copyWith(color: AppColors.onDarkBody),
            ),
            if (canRetry)
              Row(
                children: [
                  Expanded(
                    child: PrimaryButton(label: 'Retry', onPressed: onRetry),
                  ),
                ],
              ),
            ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 48),
              child: TapSurface(
                decoration: const BoxDecoration(borderRadius: AppRadius.r12),
                onPressed: onImport,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: AppSpace.s16),
                  child: Center(
                    widthFactor: 1,
                    child: Text(
                      'Import a photo instead',
                      textAlign: TextAlign.center,
                      style: AppType.label.copyWith(color: AppColors.onDark),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
