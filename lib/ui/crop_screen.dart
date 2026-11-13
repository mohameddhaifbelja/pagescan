import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

import '../core/model/corners.dart';
import '../core/model/page_size.dart';
import '../core/model/scan_filter.dart';
import 'crop_geometry.dart';
import 'crop_page_size.dart';

typedef CropConfirm =
    void Function({
      required Corners corners,
      required PageSize pageSize,
      required ScanFilter filter,
    });

const double _touchRadius = 40;
const double _handleRadius = 12;
const double _loupeSize = 120;

/// Lets the user adjust the page corners on a photo and pick size and filter.
class CropScreen extends StatefulWidget {
  const CropScreen({
    super.key,
    required this.imagePath,
    required this.initialCorners,
    required this.initialPageSize,
    required this.initialFilter,
    required this.onConfirm,
    required this.onRetake,
  });

  final String imagePath;
  final Corners initialCorners;
  final PageSize initialPageSize;
  final ScanFilter initialFilter;
  final CropConfirm onConfirm;
  final VoidCallback onRetake;

  @override
  State<CropScreen> createState() => _CropScreenState();
}

class _CropScreenState extends State<CropScreen> {
  late Corners _corners = widget.initialCorners;
  late PageSize _pageSize = widget.initialPageSize;
  late ScanFilter _filter = widget.initialFilter;
  ImageInfo? _photo;
  bool _photoFailed = false;
  late final ImageStream _stream;
  late final ImageStreamListener _listener;

  // Flutter's decoder applies EXIF orientation, so _photo is the upright
  // image whose normalized coordinates the detector and warper share.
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
    _stream = FileImage(
      File(widget.imagePath),
    ).resolve(ImageConfiguration.empty)..addListener(_listener);
  }

  @override
  void dispose() {
    _stream.removeListener(_listener);
    _photo?.dispose();
    super.dispose();
  }

  void _confirm() =>
      widget.onConfirm(corners: _corners, pageSize: _pageSize, filter: _filter);

  @override
  Widget build(BuildContext context) {
    final photo = _photo;
    final convex = _corners.isConvex;
    return Scaffold(
      appBar: AppBar(title: const Text('Adjust corners')),
      body: Column(
        children: [
          Expanded(
            child: photo != null
                ? _QuadEditor(
                    photo: photo,
                    corners: _corners,
                    onChanged: (c) => setState(() => _corners = c),
                  )
                : Center(
                    child: _photoFailed
                        ? const Text('Could not open the photo.')
                        : const CircularProgressIndicator(),
                  ),
          ),
          SafeArea(
            top: false,
            minimum: const EdgeInsets.all(12),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                CropPageSizePicker(
                  value: _pageSize,
                  onChanged: (s) => setState(() => _pageSize = s),
                ),
                const SizedBox(height: 8),
                SegmentedButton<ScanFilter>(
                  segments: const [
                    ButtonSegment(
                      value: ScanFilter.original,
                      label: Text('Color'),
                    ),
                    ButtonSegment(
                      value: ScanFilter.grayscale,
                      label: Text('Gray'),
                    ),
                    ButtonSegment(
                      value: ScanFilter.blackWhite,
                      label: Text('B&W'),
                    ),
                  ],
                  selected: {_filter},
                  onSelectionChanged: (s) => setState(() => _filter = s.single),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    OutlinedButton(
                      onPressed: widget.onRetake,
                      child: const Text('Retake'),
                    ),
                    Expanded(
                      child: convex
                          ? const SizedBox.shrink()
                          : Text(
                              'Corners overlap. Drag them apart to confirm.',
                              textAlign: TextAlign.center,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: Theme.of(context).textTheme.bodySmall
                                  ?.copyWith(
                                    color: Theme.of(context).colorScheme.error,
                                  ),
                            ),
                    ),
                    FilledButton(
                      onPressed: convex && photo != null ? _confirm : null,
                      child: const Text('Confirm'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// The fitted photo with the quad, four draggable handles and a loupe.
class _QuadEditor extends StatefulWidget {
  const _QuadEditor({
    required this.photo,
    required this.corners,
    required this.onChanged,
  });

  final ImageInfo photo;
  final Corners corners;
  final ValueChanged<Corners> onChanged;

  @override
  State<_QuadEditor> createState() => _QuadEditorState();
}

class _QuadEditorState extends State<_QuadEditor> {
  ({int index, Offset grab})? _drag;

  void _start(Offset touch, List<Offset> handles) {
    final index = nearestHandle(handles, touch, _touchRadius);
    if (index == null) return;
    setState(() => _drag = (index: index, grab: handles[index] - touch));
  }

  void _update(Offset touch, Rect imageRect) {
    final drag = _drag;
    if (drag == null) return;
    widget.onChanged(
      widget.corners.copyWithCorner(
        drag.index,
        displayToNorm(touch + drag.grab, imageRect),
      ),
    );
  }

  void _end() => setState(() => _drag = null);

  @override
  Widget build(BuildContext context) {
    final image = widget.photo.image;
    final colors = Theme.of(context).colorScheme;
    return LayoutBuilder(
      builder: (context, constraints) {
        final area = constraints.biggest;
        final rect = fitImageRect(
          Size(image.width.toDouble(), image.height.toDouble()),
          area,
        );
        final handles = [
          for (final p in widget.corners.asList) normToDisplay(p, rect),
        ];
        final drag = _drag;
        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          dragStartBehavior: DragStartBehavior.down,
          onPanStart: (d) => _start(d.localPosition, handles),
          onPanUpdate: (d) => _update(d.localPosition, rect),
          onPanEnd: (_) => _end(),
          onPanCancel: _end,
          child: Stack(
            children: [
              Positioned.fromRect(
                rect: rect,
                child: RawImage(
                  key: const Key('crop-image'),
                  image: image,
                  fit: BoxFit.fill,
                ),
              ),
              Positioned.fill(
                child: CustomPaint(
                  painter: _QuadPainter(
                    handles,
                    widget.corners.isConvex ? colors.primary : colors.error,
                  ),
                ),
              ),
              for (final (i, h) in handles.indexed)
                Positioned(
                  key: Key('corner-$i'),
                  left: h.dx - _handleRadius,
                  top: h.dy - _handleRadius,
                  width: _handleRadius * 2,
                  height: _handleRadius * 2,
                  child: const SizedBox.shrink(),
                ),
              if (drag != null) _loupe(area, handles[drag.index]),
            ],
          ),
        );
      },
    );
  }

  Widget _loupe(Size area, Offset target) {
    final center = loupeCenter(area, target, _loupeSize);
    return Positioned(
      left: center.dx - _loupeSize / 2,
      top: center.dy - _loupeSize / 2,
      child: RawMagnifier(
        size: const Size.square(_loupeSize),
        magnificationScale: 2.5,
        focalPointOffset: target - center,
        clipBehavior: Clip.hardEdge,
        decoration: const MagnifierDecoration(
          shape: CircleBorder(side: BorderSide(color: Colors.white, width: 2)),
        ),
      ),
    );
  }
}

class _QuadPainter extends CustomPainter {
  _QuadPainter(this.handles, this.color);

  final List<Offset> handles;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final stroke = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2;
    canvas.drawPath(Path()..addPolygon(handles, true), stroke);
    stroke.strokeWidth = 3;
    // Rings, not dots, so the loupe shows the page corner under each handle.
    for (final h in handles) {
      canvas.drawCircle(h, _handleRadius, stroke);
    }
  }

  @override
  bool shouldRepaint(_QuadPainter old) =>
      old.color != color || !listEquals(old.handles, handles);
}
