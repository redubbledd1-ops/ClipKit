import 'dart:io';

import 'package:flutter/material.dart';

import '../../core/models/crop_preset.dart';

enum _Handle {
  move,
  topLeft,
  topRight,
  bottomLeft,
  bottomRight,
  topMid,
  bottomMid,
  leftMid,
  rightMid,
}

/// Visual crop editor: a representative video frame with a draggable crop
/// box. The box itself moves it; 4 edge-midpoint handles resize one side
/// at a time; 4 corner handles resize two sides at once. Reports the
/// crop rectangle in source-pixel coordinates via [onChanged].
///
/// Dragging is computed from the *cumulative* distance since the drag
/// started (not per-frame deltas), so it tracks the cursor exactly even
/// when zoomed out far enough that small per-frame moves would otherwise
/// round away to nothing and make the box feel laggy/stuck.
class CropOverlay extends StatefulWidget {
  final File thumbnail;
  final int sourceWidth;
  final int sourceHeight;
  final CropRect rect;
  final ValueChanged<CropRect> onChanged;
  final double maxWidth;

  const CropOverlay({
    super.key,
    required this.thumbnail,
    required this.sourceWidth,
    required this.sourceHeight,
    required this.rect,
    required this.onChanged,
    this.maxWidth = 480,
  });

  @override
  State<CropOverlay> createState() => _CropOverlayState();
}

class _CropOverlayState extends State<CropOverlay> {
  static const _handleSize = 16.0;
  static const _minSizePx = 20;

  _Handle? _activeHandle;
  CropRect? _dragStartRect;
  Offset? _dragStartGlobal;
  double _scale = 1;

  @override
  Widget build(BuildContext context) {
    final displayWidth = widget.maxWidth;
    final displayHeight =
        displayWidth * widget.sourceHeight / widget.sourceWidth;
    _scale = displayWidth / widget.sourceWidth;

    final left = widget.rect.x * _scale;
    final top = widget.rect.y * _scale;
    final width = widget.rect.width * _scale;
    final height = widget.rect.height * _scale;

    return ClipRect(
      child: SizedBox(
        width: displayWidth,
        height: displayHeight,
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            Positioned.fill(
              child: Image.file(widget.thumbnail, fit: BoxFit.fill),
            ),
            Positioned.fill(
              child: IgnorePointer(
                child: CustomPaint(
                  painter:
                      _DimPainter(Rect.fromLTWH(left, top, width, height)),
                ),
              ),
            ),
            Positioned(
              left: left,
              top: top,
              width: width,
              height: height,
              child: _dragArea(
                handle: _Handle.move,
                cursor: SystemMouseCursors.move,
                child: Container(
                  decoration: BoxDecoration(
                    border: Border.all(color: Colors.white, width: 2),
                  ),
                ),
              ),
            ),
            for (final entry in {
              _Handle.topLeft: Offset(left, top),
              _Handle.topRight: Offset(left + width, top),
              _Handle.bottomLeft: Offset(left, top + height),
              _Handle.bottomRight: Offset(left + width, top + height),
            }.entries)
              _buildHandle(
                entry.value,
                entry.key,
                _cursorForCorner(entry.key),
              ),
            for (final entry in {
              _Handle.topMid: Offset(left + width / 2, top),
              _Handle.bottomMid: Offset(left + width / 2, top + height),
              _Handle.leftMid: Offset(left, top + height / 2),
              _Handle.rightMid: Offset(left + width, top + height / 2),
            }.entries)
              _buildHandle(
                entry.value,
                entry.key,
                _cursorForMid(entry.key),
              ),
          ],
        ),
      ),
    );
  }

  MouseCursor _cursorForCorner(_Handle handle) {
    return handle == _Handle.topLeft || handle == _Handle.bottomRight
        ? SystemMouseCursors.resizeUpLeftDownRight
        : SystemMouseCursors.resizeUpRightDownLeft;
  }

  MouseCursor _cursorForMid(_Handle handle) {
    return handle == _Handle.topMid || handle == _Handle.bottomMid
        ? SystemMouseCursors.resizeUpDown
        : SystemMouseCursors.resizeLeftRight;
  }

  Widget _buildHandle(Offset center, _Handle handle, MouseCursor cursor) {
    return Positioned(
      left: center.dx - _handleSize / 2,
      top: center.dy - _handleSize / 2,
      width: _handleSize,
      height: _handleSize,
      child: _dragArea(
        handle: handle,
        cursor: cursor,
        child: Container(
          decoration: BoxDecoration(
            color: Colors.white,
            border: Border.all(color: Colors.black45),
            shape: BoxShape.circle,
          ),
        ),
      ),
    );
  }

  Widget _dragArea({
    required _Handle handle,
    required MouseCursor cursor,
    required Widget child,
  }) {
    return MouseRegion(
      cursor: cursor,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onPanStart: (details) {
          _activeHandle = handle;
          _dragStartRect = widget.rect;
          _dragStartGlobal = details.globalPosition;
        },
        onPanUpdate: (details) => _updateDrag(details.globalPosition),
        onPanEnd: (_) => _endDrag(),
        onPanCancel: _endDrag,
        child: child,
      ),
    );
  }

  void _endDrag() {
    _activeHandle = null;
    _dragStartRect = null;
    _dragStartGlobal = null;
  }

  void _updateDrag(Offset globalPosition) {
    final handle = _activeHandle;
    final start = _dragStartRect;
    final startGlobal = _dragStartGlobal;
    if (handle == null || start == null || startGlobal == null) return;

    final totalDelta = globalPosition - startGlobal;
    final dx = totalDelta.dx / _scale;
    final dy = totalDelta.dy / _scale;

    widget.onChanged(_computeRect(handle, start, dx, dy));
  }

  CropRect _computeRect(_Handle handle, CropRect start, double dx, double dy) {
    var x = start.x;
    var y = start.y;
    var width = start.width;
    var height = start.height;

    final affectsLeft = handle == _Handle.topLeft ||
        handle == _Handle.bottomLeft ||
        handle == _Handle.leftMid;
    final affectsRight = handle == _Handle.topRight ||
        handle == _Handle.bottomRight ||
        handle == _Handle.rightMid;
    final affectsTop = handle == _Handle.topLeft ||
        handle == _Handle.topRight ||
        handle == _Handle.topMid;
    final affectsBottom = handle == _Handle.bottomLeft ||
        handle == _Handle.bottomRight ||
        handle == _Handle.bottomMid;

    if (handle == _Handle.move) {
      x = (x + dx.round()).clamp(0, widget.sourceWidth - width);
      y = (y + dy.round()).clamp(0, widget.sourceHeight - height);
      return CropRect(x: x, y: y, width: width, height: height);
    }

    if (affectsLeft) {
      x += dx.round();
      width -= dx.round();
    }
    if (affectsRight) {
      width += dx.round();
    }
    if (affectsTop) {
      y += dy.round();
      height -= dy.round();
    }
    if (affectsBottom) {
      height += dy.round();
    }

    x = x.clamp(0, widget.sourceWidth - _minSizePx);
    y = y.clamp(0, widget.sourceHeight - _minSizePx);
    width = width.clamp(_minSizePx, widget.sourceWidth - x);
    height = height.clamp(_minSizePx, widget.sourceHeight - y);

    return CropRect(x: x, y: y, width: width, height: height);
  }
}

class _DimPainter extends CustomPainter {
  final Rect hole;
  _DimPainter(this.hole);

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..color = Colors.black.withValues(alpha: 0.5);
    final outer = Path()
      ..addRect(Rect.fromLTWH(0, 0, size.width, size.height));
    final inner = Path()..addRect(hole);
    final diff = Path.combine(PathOperation.difference, outer, inner);
    canvas.drawPath(diff, paint);
  }

  @override
  bool shouldRepaint(covariant _DimPainter oldDelegate) =>
      oldDelegate.hole != hole;
}
