import 'dart:io';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;

/// Horizontal drag-to-reorder timeline for Merge: each clip is a block
/// whose width follows its own duration and shows a frame of the clip, so
/// order and relative length are visible at a glance. By default it auto-
/// fits so every clip is visible without scrolling; once the user zooms
/// (zoom buttons, or Ctrl+scroll) that default stops adjusting. Plain
/// scroll pans the timeline instead.
class MergeTimeline extends StatefulWidget {
  final List<String> paths;
  final Map<String, Duration> durations;
  final Map<String, File> thumbnails;
  final void Function(int oldIndex, int newIndex) onReorder;
  final void Function(int index) onRemove;

  const MergeTimeline({
    super.key,
    required this.paths,
    required this.durations,
    required this.thumbnails,
    required this.onReorder,
    required this.onRemove,
  });

  @override
  State<MergeTimeline> createState() => _MergeTimelineState();
}

class _MergeTimelineState extends State<MergeTimeline> {
  static const _minPxPerSec = 0.2;
  static const _maxPxPerSec = 200.0;
  static const _minBlockWidth = 40.0;
  static const _maxBlockWidth = 96.0;
  static const _blockGap = 3.0;
  static const _blockHeight = 60.0;
  static const _fallbackDuration = Duration(seconds: 5);

  final _scrollController = ScrollController();
  double? _manualPixelsPerSecond;

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  double _totalSeconds() {
    var total = 0.0;
    for (final path in widget.paths) {
      total += (widget.durations[path] ?? _fallbackDuration).inMilliseconds /
          1000;
    }
    return total;
  }

  double _autoFitPixelsPerSecond(double availableWidth) {
    final totalSeconds = _totalSeconds();
    if (totalSeconds <= 0) return 20;
    final gaps = _blockGap * 2 * widget.paths.length;
    final pxPerSec = (availableWidth - gaps) / totalSeconds;
    return pxPerSec.clamp(_minPxPerSec, _maxPxPerSec);
  }

  double _blockWidthFor(String path, double pixelsPerSecond) {
    final duration = widget.durations[path] ?? _fallbackDuration;
    return (duration.inMilliseconds / 1000 * pixelsPerSecond)
        .clamp(_minBlockWidth, _maxBlockWidth);
  }

  /// How much consecutive blocks should overlap (lay partly on top of
  /// each other) so every clip stays a readable size instead of
  /// shrinking into an unreadable sliver once there are many of them.
  /// Always leaves at least a third of a block visible.
  double _overlapFor(double availableWidth, List<double> widths) {
    if (widths.length < 2) return 0;
    final natural =
        widths.fold(0.0, (sum, w) => sum + w) + _blockGap * 2 * widths.length;
    if (natural <= availableWidth) return 0;
    final excess = natural - availableWidth;
    final perGap = excess / (widths.length - 1);
    final smallest = widths.reduce((a, b) => a < b ? a : b);
    return perGap.clamp(0, smallest * 0.65);
  }

  void _zoom(double factor, double availableWidth) {
    setState(() {
      final current =
          _manualPixelsPerSecond ?? _autoFitPixelsPerSecond(availableWidth);
      _manualPixelsPerSecond =
          (current * factor).clamp(_minPxPerSec, _maxPxPerSec);
    });
  }

  void _pan(double deltaY) {
    if (!_scrollController.hasClients) return;
    final max = _scrollController.position.maxScrollExtent;
    final next = (_scrollController.offset + deltaY).clamp(0.0, max);
    _scrollController.jumpTo(next);
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final pixelsPerSecond = _manualPixelsPerSecond ??
            _autoFitPixelsPerSecond(constraints.maxWidth);
        final widths = widget.paths
            .map((path) => _blockWidthFor(path, pixelsPerSecond))
            .toList();
        final overlap = _overlapFor(constraints.maxWidth, widths);

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Text('Timeline', style: Theme.of(context).textTheme.labelLarge),
                const SizedBox(width: 8),
                Flexible(
                  child: Text(
                    '(Ctrl+scroll or the buttons to zoom, scroll to pan, '
                    'drag a clip to reorder)',
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ),
                const Spacer(),
                IconButton(
                  icon: const Icon(Icons.zoom_out),
                  tooltip: 'Zoom out',
                  onPressed: () => _zoom(0.8, constraints.maxWidth),
                ),
                IconButton(
                  icon: const Icon(Icons.zoom_in),
                  tooltip: 'Zoom in',
                  onPressed: () => _zoom(1.25, constraints.maxWidth),
                ),
              ],
            ),
            SizedBox(
              height: _blockHeight,
              child: Listener(
                onPointerSignal: (event) {
                  if (event is! PointerScrollEvent) return;
                  if (HardwareKeyboard.instance.isControlPressed) {
                    _zoom(event.scrollDelta.dy < 0 ? 1.1 : 0.9,
                        constraints.maxWidth);
                  } else {
                    _pan(event.scrollDelta.dy);
                  }
                },
                child: ReorderableListView.builder(
                  scrollController: _scrollController,
                  scrollDirection: Axis.horizontal,
                  buildDefaultDragHandles: false,
                  onReorderItem: widget.onReorder,
                  itemCount: widget.paths.length,
                  itemBuilder: (context, index) {
                    final path = widget.paths[index];
                    final duration =
                        widget.durations[path] ?? _fallbackDuration;
                    final width = widths[index];

                    return Padding(
                      key: ValueKey('$path#$index'),
                      padding: EdgeInsets.only(
                        left: index == 0 ? _blockGap : _blockGap - overlap,
                        right: _blockGap,
                      ),
                      child: ReorderableDragStartListener(
                        index: index,
                        child: SizedBox(
                          width: width,
                          child: _buildBlock(context, index, path, duration),
                        ),
                      ),
                    );
                  },
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _buildBlock(
    BuildContext context,
    int index,
    String path,
    Duration duration,
  ) {
    final thumbnail = widget.thumbnails[path];

    return Tooltip(
      message: '${index + 1}. ${p.basename(path)} (${_formatDuration(duration)})',
      child: Card(
        margin: EdgeInsets.zero,
        clipBehavior: Clip.antiAlias,
        child: Stack(
          fit: StackFit.expand,
          children: [
            if (thumbnail != null)
              Image.file(thumbnail, fit: BoxFit.cover)
            else
              Container(
                  color: Theme.of(context).colorScheme.surfaceContainerHighest),
            Positioned(
              left: 2,
              bottom: 2,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
                decoration: BoxDecoration(
                  color: Colors.black54,
                  borderRadius: BorderRadius.circular(3),
                ),
                child: Text(
                  '${index + 1}',
                  style: const TextStyle(color: Colors.white, fontSize: 10),
                ),
              ),
            ),
            Positioned(
              top: 0,
              right: 0,
              child: IconButton(
                icon: const Icon(Icons.close, size: 14, color: Colors.white),
                onPressed: () => widget.onRemove(index),
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(),
                visualDensity: VisualDensity.compact,
                style: IconButton.styleFrom(
                  backgroundColor: Colors.black54,
                  minimumSize: const Size(18, 18),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  String _formatDuration(Duration d) {
    final minutes = d.inMinutes.remainder(60).toString().padLeft(2, '0');
    final seconds = d.inSeconds.remainder(60).toString().padLeft(2, '0');
    return '$minutes:$seconds';
  }
}
