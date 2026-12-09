import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;

/// Horizontal drag-to-reorder timeline for Merge: each clip is a block
/// whose width follows its own duration, so the order and relative length
/// of the final video is visible at a glance. Mouse wheel zooms in/out.
class MergeTimeline extends StatefulWidget {
  final List<String> paths;
  final Map<String, Duration> durations;
  final void Function(int oldIndex, int newIndex) onReorder;
  final void Function(int index) onRemove;

  const MergeTimeline({
    super.key,
    required this.paths,
    required this.durations,
    required this.onReorder,
    required this.onRemove,
  });

  @override
  State<MergeTimeline> createState() => _MergeTimelineState();
}

class _MergeTimelineState extends State<MergeTimeline> {
  static const _minPxPerSec = 2.0;
  static const _maxPxPerSec = 200.0;
  static const _minBlockWidth = 72.0;
  static const _fallbackDuration = Duration(seconds: 5);

  double _pixelsPerSecond = 20;

  void _zoom(double factor) {
    setState(() {
      _pixelsPerSecond =
          (_pixelsPerSecond * factor).clamp(_minPxPerSec, _maxPxPerSec);
    });
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Text('Timeline', style: Theme.of(context).textTheme.labelLarge),
            const SizedBox(width: 8),
            Text(
              '(scroll to zoom, drag a clip to reorder)',
              style: Theme.of(context).textTheme.bodySmall,
            ),
            const Spacer(),
            IconButton(
              icon: const Icon(Icons.zoom_out),
              tooltip: 'Zoom out',
              onPressed: () => _zoom(0.8),
            ),
            IconButton(
              icon: const Icon(Icons.zoom_in),
              tooltip: 'Zoom in',
              onPressed: () => _zoom(1.25),
            ),
          ],
        ),
        Expanded(
          child: Listener(
            onPointerSignal: (event) {
              if (event is PointerScrollEvent) {
                _zoom(event.scrollDelta.dy < 0 ? 1.1 : 0.9);
              }
            },
            child: ReorderableListView.builder(
              scrollDirection: Axis.horizontal,
              onReorderItem: widget.onReorder,
              itemCount: widget.paths.length,
              itemBuilder: (context, index) {
                final path = widget.paths[index];
                final duration = widget.durations[path] ?? _fallbackDuration;
                final width =
                    (duration.inMilliseconds / 1000 * _pixelsPerSecond)
                        .clamp(_minBlockWidth, 2000.0);

                return Padding(
                  key: ValueKey('$path#$index'),
                  padding: const EdgeInsets.symmetric(horizontal: 2),
                  child: SizedBox(
                    width: width,
                    child: Card(
                      margin: EdgeInsets.zero,
                      clipBehavior: Clip.antiAlias,
                      child: Stack(
                        children: [
                          Padding(
                            padding: const EdgeInsets.all(8),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisAlignment: MainAxisAlignment.end,
                              children: [
                                Text(
                                  '${index + 1}. ${p.basename(path)}',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: Theme.of(context).textTheme.bodySmall,
                                ),
                                Text(
                                  _formatDuration(duration),
                                  style: Theme.of(context).textTheme.labelSmall,
                                ),
                              ],
                            ),
                          ),
                          Positioned(
                            top: 0,
                            right: 0,
                            child: IconButton(
                              icon: const Icon(Icons.close, size: 16),
                              onPressed: () => widget.onRemove(index),
                              padding: EdgeInsets.zero,
                              constraints: const BoxConstraints(),
                              visualDensity: VisualDensity.compact,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
        ),
      ],
    );
  }

  String _formatDuration(Duration d) {
    final minutes = d.inMinutes.remainder(60).toString().padLeft(2, '0');
    final seconds = d.inSeconds.remainder(60).toString().padLeft(2, '0');
    return '$minutes:$seconds';
  }
}
