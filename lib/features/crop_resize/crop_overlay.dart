import 'dart:io';

import 'package:flutter/material.dart';

import '../../core/models/crop_preset.dart';

enum _Corner { topLeft, topRight, bottomLeft, bottomRight }

/// Visual crop editor: a representative video frame with a draggable crop
/// box (corner handles to resize, drag the box itself to move). Reports
/// the crop rectangle in source-pixel coordinates via [onChanged].
class CropOverlay extends StatelessWidget {
  static const _handleSize = 16.0;
  static const _minSizePx = 20;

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
  Widget build(BuildContext context) {
    final displayWidth = maxWidth;
    final displayHeight = displayWidth * sourceHeight / sourceWidth;
    final scale = displayWidth / sourceWidth;

    final left = rect.x * scale;
    final top = rect.y * scale;
    final width = rect.width * scale;
    final height = rect.height * scale;

    return ClipRect(
      child: SizedBox(
        width: displayWidth,
        height: displayHeight,
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            Positioned.fill(
              child: Image.file(thumbnail, fit: BoxFit.fill),
            ),
            Positioned.fill(
              child: IgnorePointer(
                child: CustomPaint(
                  painter: _DimPainter(Rect.fromLTWH(left, top, width, height)),
                ),
              ),
            ),
            Positioned(
              left: left,
              top: top,
              width: width,
              height: height,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onPanUpdate: (details) => _move(details.delta, scale),
                child: Container(
                  decoration: BoxDecoration(
                    border: Border.all(color: Colors.white, width: 2),
                  ),
                ),
              ),
            ),
            for (final entry in {
              _Corner.topLeft: Offset(left, top),
              _Corner.topRight: Offset(left + width, top),
              _Corner.bottomLeft: Offset(left, top + height),
              _Corner.bottomRight: Offset(left + width, top + height),
            }.entries)
              Positioned(
                left: entry.value.dx - _handleSize / 2,
                top: entry.value.dy - _handleSize / 2,
                width: _handleSize,
                height: _handleSize,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onPanUpdate: (details) => _resize(entry.key, details.delta, scale),
                  child: Container(
                    decoration: BoxDecoration(
                      color: Colors.white,
                      border: Border.all(color: Colors.black45),
                      shape: BoxShape.circle,
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  void _move(Offset delta, double scale) {
    final dx = (delta.dx / scale).round();
    final dy = (delta.dy / scale).round();
    final x = (rect.x + dx).clamp(0, sourceWidth - rect.width);
    final y = (rect.y + dy).clamp(0, sourceHeight - rect.height);
    onChanged(CropRect(x: x, y: y, width: rect.width, height: rect.height));
  }

  void _resize(_Corner corner, Offset delta, double scale) {
    final dx = (delta.dx / scale).round();
    final dy = (delta.dy / scale).round();

    var x = rect.x;
    var y = rect.y;
    var width = rect.width;
    var height = rect.height;

    switch (corner) {
      case _Corner.topLeft:
        x += dx;
        y += dy;
        width -= dx;
        height -= dy;
      case _Corner.topRight:
        y += dy;
        width += dx;
        height -= dy;
      case _Corner.bottomLeft:
        x += dx;
        width -= dx;
        height += dy;
      case _Corner.bottomRight:
        width += dx;
        height += dy;
    }

    x = x.clamp(0, sourceWidth - _minSizePx);
    y = y.clamp(0, sourceHeight - _minSizePx);
    width = width.clamp(_minSizePx, sourceWidth - x);
    height = height.clamp(_minSizePx, sourceHeight - y);

    onChanged(CropRect(x: x, y: y, width: width, height: height));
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
