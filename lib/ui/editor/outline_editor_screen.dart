import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/model/corners.dart';
import '../../core/model/page_outline.dart';
import '../../core/model/page_size_choice.dart';
import '../theme/app_theme.dart';
import '../theme/tokens.dart';
import '../widgets/buttons.dart';
import '../widgets/square_icon_button.dart';
import '../widgets/tap_surface.dart';
import 'outline_canvas.dart';
import 'page_size_row.dart';

typedef OutlineConfirm =
    void Function(PageOutline outline, PageSizeChoice pageSize);

/// The editor's photo, decoded upright and at most 2048 px on its long side.
ImageProvider editorPhoto(String path) => ResizeImage(
  FileImage(File(path)),
  width: 2048,
  height: 2048,
  policy: ResizeImagePolicy.fit,
);

/// Lets the user fix the detected page outline on a photo, pick a page size and flatten the page.
class OutlineEditorScreen extends StatefulWidget {
  const OutlineEditorScreen({
    super.key,
    required this.photoPath,
    required this.initialOutline,
    required this.initialPageSize,
    required this.pageLabel,
    required this.autoDetected,
    required this.onConfirm,
    required this.onRetake,
    required this.onBack,
    required this.onDetectAgain,
  });

  final String photoPath;

  /// The detected outline, or null to start from an inset rectangle.
  final PageOutline? initialOutline;
  final PageSizeChoice initialPageSize;

  /// The title, such as "Adjust page 4".
  final String pageLabel;
  final bool autoDetected;
  final OutlineConfirm onConfirm;
  final VoidCallback onRetake;
  final VoidCallback onBack;
  final Future<PageOutline?> Function() onDetectAgain;

  @override
  State<OutlineEditorScreen> createState() => _OutlineEditorScreenState();
}

/// The photo area never gets shorter than this while the panel's chips and buttons still fit.
const _canvasFloor = 200.0;

/// Padding 32 + one 16 px gap + 16 px spare for buttons past 56 px at large text, a 48 px chip row, the buttons.
double _panelFloor({required bool stacked}) =>
    4 * AppSpace.s16 + 48 + (stacked ? 2 * 56 + AppSpace.s12 : 56);

/// How tall [text] lays out as the header caption in [width].
double _captionHeight(BuildContext context, String text, double width) {
  final painter = TextPainter(
    text: TextSpan(
      text: text,
      style: DefaultTextStyle.of(context).style.merge(AppType.caption),
    ),
    textDirection: Directionality.of(context),
    textScaler: MediaQuery.textScalerOf(context),
    maxLines: 2,
    ellipsis: '…',
  )..layout(maxWidth: width);
  final height = painter.height;
  painter.dispose();
  return height;
}

/// Flatten above Retake when the row is too narrow for the text and the window tall enough.
bool _stackButtons(BuildContext context, double width) =>
    MediaQuery.sizeOf(context).height >= 480 &&
    width - 2 * AppSpace.s16 < 280 * MediaQuery.textScalerOf(context).scale(1);

class _OutlineEditorScreenState extends State<OutlineEditorScreen> {
  late PageOutline _outline =
      widget.initialOutline ?? PageOutline(Corners.inset());
  late PageSizeChoice _pageSize = widget.initialPageSize;
  late bool _autoDetected = widget.autoDetected;
  bool _detecting = false;
  ImageInfo? _photo;
  bool _photoFailed = false;
  late final ImageStream _stream;
  late final ImageStreamListener _listener;

  // Flutter's decoder applies EXIF orientation, so the outline is normalised to the upright photo.
  @override
  void initState() {
    super.initState();
    _listener = ImageStreamListener(
      (info, _) => setState(() {
        _photo?.dispose();
        _photo = info;
      }),
      onError: (_, _) => setState(() => _photoFailed = true),
    );
    _stream = editorPhoto(widget.photoPath).resolve(ImageConfiguration.empty)
      ..addListener(_listener);
  }

  @override
  void dispose() {
    _stream.removeListener(_listener);
    _photo?.dispose();
    super.dispose();
  }

  Future<void> _detectAgain() async {
    setState(() => _detecting = true);
    final before = _outline;
    try {
      final found = await widget.onDetectAgain();
      if (!mounted) return;
      if (_outline != before) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('Kept your changes.')));
      } else if (found == null) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('No page found. Drag the corners yourself.'),
          ),
        );
      } else {
        setState(() {
          _outline = found;
          _autoDetected = true;
        });
      }
    } finally {
      if (mounted) setState(() => _detecting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final photo = _photo;
    final flattenable = _outline.isValid;
    return Theme(
      data: AppTheme.dark,
      child: Scaffold(
        backgroundColor: AppColors.darkGround,
        body: SafeArea(
          child: LayoutBuilder(
            builder: (context, constraints) {
              final stacked = _stackButtons(context, constraints.maxWidth);
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _header(),
                  Expanded(
                    child: LayoutBuilder(
                      builder: (context, below) {
                        final caption =
                            AppSpace.s4 +
                            _captionHeight(
                              context,
                              _caption,
                              below.maxWidth - 2 * AppSpace.s16,
                            );
                        final panelFloor = _panelFloor(stacked: stacked);
                        final withCaption =
                            below.maxHeight -
                                AppSpace.s16 -
                                caption -
                                panelFloor >=
                            _canvasFloor;
                        final photoAndPanel =
                            below.maxHeight -
                            AppSpace.s16 -
                            (withCaption ? caption : 0);
                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            if (withCaption)
                              Padding(
                                padding: const EdgeInsets.fromLTRB(
                                  AppSpace.s16,
                                  AppSpace.s4,
                                  AppSpace.s16,
                                  0,
                                ),
                                child: Text(
                                  _caption,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  textAlign: TextAlign.center,
                                  style: AppType.caption.copyWith(
                                    color: AppColors.onDarkMuted,
                                  ),
                                ),
                              ),
                            const SizedBox(height: AppSpace.s16),
                            Expanded(
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: AppSpace.s16,
                                ),
                                child: ClipRRect(
                                  borderRadius: AppRadius.r24,
                                  child: ColoredBox(
                                    color: AppColors.onDarkSurface,
                                    child: photo != null
                                        ? OutlineCanvas(
                                            photo: photo.image,
                                            outline: _outline,
                                            onChanged: (o) =>
                                                setState(() => _outline = o),
                                          )
                                        : Center(
                                            child: _photoFailed
                                                ? Text(
                                                    'Could not open the photo.',
                                                    style: AppType.bodySmall
                                                        .copyWith(
                                                          color: AppColors
                                                              .onDarkBody,
                                                        ),
                                                  )
                                                : const CircularProgressIndicator(),
                                          ),
                                  ),
                                ),
                              ),
                            ),
                            ConstrainedBox(
                              constraints: BoxConstraints(
                                maxHeight: math.max(
                                  math.min(
                                    constraints.maxHeight * 0.45,
                                    photoAndPanel - _canvasFloor,
                                  ),
                                  panelFloor,
                                ),
                              ),
                              child: Padding(
                                padding: const EdgeInsets.all(AppSpace.s16),
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  spacing: AppSpace.s16,
                                  children: [
                                    Flexible(
                                      child: SingleChildScrollView(
                                        child: Column(
                                          spacing: AppSpace.s16,
                                          children: [
                                            PageSizeRow(
                                              value: _pageSize,
                                              onChanged: (s) =>
                                                  setState(() => _pageSize = s),
                                            ),
                                            _HintLine(invalid: !flattenable),
                                          ],
                                        ),
                                      ),
                                    ),
                                    _ButtonRow(
                                      stacked: stacked,
                                      onRetake: widget.onRetake,
                                      onFlatten: flattenable && photo != null
                                          ? () => widget.onConfirm(
                                              _outline,
                                              _pageSize,
                                            )
                                          : null,
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ],
                        );
                      },
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _header() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpace.s16,
        AppSpace.s8,
        AppSpace.s16,
        0,
      ),
      child: Row(
        children: [
          SquareIconButton(
            icon: Icons.chevron_left,
            semanticLabel: 'Back',
            tone: AppTone.dark,
            onPressed: widget.onBack,
          ),
          Expanded(
            child: Text(
              widget.pageLabel,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: AppType.title.copyWith(color: AppColors.onDark),
            ),
          ),
          if (_detecting)
            Semantics(
              label: 'Finding edges',
              child: const SizedBox.square(
                dimension: 48,
                child: Padding(
                  padding: EdgeInsets.all(AppSpace.s12),
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
              ),
            )
          else
            SquareIconButton(
              icon: Icons.auto_awesome,
              semanticLabel: 'Find edges again',
              tone: AppTone.dark,
              onPressed: _detectAgain,
            ),
        ],
      ),
    );
  }

  String get _caption => _autoDetected
      ? 'Edges found for you'
      : 'Drag the corners to the page edges';
}

/// The how-to hint, or the reason "Flatten page" is off when the outline cannot be flattened.
class _HintLine extends StatelessWidget {
  const _HintLine({required this.invalid});

  final bool invalid;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: AppSpace.s8),
      child: Semantics(
        liveRegion: invalid,
        child: Row(
          spacing: AppSpace.s12,
          children: [
            Transform.rotate(
              angle: math.pi / 4,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: invalid ? AppColors.danger : AppColors.outline,
                  borderRadius: const BorderRadius.all(Radius.circular(4)),
                ),
                child: const SizedBox.square(dimension: 12),
              ),
            ),
            Expanded(
              child: Text(
                invalid
                    ? "This shape can't be flattened. Drag the corners out to the page corners."
                    : 'Drag a side handle to follow a curled edge. Tap a side to add one.',
                style: AppType.bodySmall.copyWith(color: AppColors.onDarkBody),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Retake beside Flatten, or Flatten above Retake at full width.
class _ButtonRow extends StatelessWidget {
  const _ButtonRow({
    required this.stacked,
    required this.onRetake,
    required this.onFlatten,
  });

  final bool stacked;
  final VoidCallback onRetake;
  final VoidCallback? onFlatten;

  @override
  Widget build(BuildContext context) {
    final flatten = PrimaryButton(
      label: 'Flatten page',
      icon: Icons.check,
      onPressed: onFlatten,
    );
    final retake = _RetakeButton(onPressed: onRetake);
    return stacked
        ? Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: AppSpace.s12,
            children: [flatten, retake],
          )
        : Row(
            spacing: AppSpace.s12,
            children: [
              retake,
              Expanded(child: flatten),
            ],
          );
  }
}

class _RetakeButton extends StatelessWidget {
  const _RetakeButton({required this.onPressed});

  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return TapSurface(
      decoration: const BoxDecoration(
        color: AppColors.onDarkSurface,
        borderRadius: AppRadius.r16,
      ),
      onPressed: onPressed,
      child: SizedBox(
        height: 56,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: AppSpace.s16),
          child: Center(
            widthFactor: 1,
            child: Text(
              'Retake',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppType.title.copyWith(color: AppColors.onDark),
            ),
          ),
        ),
      ),
    );
  }
}
