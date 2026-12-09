import 'package:flutter/material.dart';

import '../../core/ffmpeg/ffprobe_service.dart';
import '../../core/library/media_library.dart';
import '../../core/models/job_status.dart';
import '../../core/models/skipped_file.dart';
import '../../core/queue/job_queue.dart';
import '../shared/job_list_tile.dart';
import '../shared/media_library_panel.dart';
import '../shared/output_folder_picker.dart';
import '../shared/skipped_files_list.dart';
import 'trim_controller.dart';
import 'trim_player.dart';

/// Trim tool: cut a clip down to [start, end) with a plain stream copy
/// (fast, no quality loss). Plays the actual file (video and audio) so
/// the user can scrub to an exact moment by eye and ear, zoom into the
/// timeline for millisecond precision, and grab the current playback
/// position as the start or end point. The same start/end applies to
/// every selected file, same as Crop's single rect. Works off the shared
/// file library.
class TrimScreen extends StatefulWidget {
  final MediaLibrary library;
  final JobQueue queue;

  const TrimScreen({super.key, required this.library, required this.queue});

  @override
  State<TrimScreen> createState() => _TrimScreenState();
}

class _TrimScreenState extends State<TrimScreen> {
  final _controller = TrimController();
  final _ffprobeService = FfprobeService();
  final _playerController = TrimPlayerController();

  final _startController = TextEditingController(text: '0:00.000');
  final _endController = TextEditingController(text: '0:00.000');

  String? _outputDir;
  bool _isAddingFiles = false;
  final List<SkippedFile> _skippedFiles = [];

  String? _previewPath;
  Duration? _previewDuration;
  Duration _playerPosition = Duration.zero;
  bool _playerPlaying = false;
  bool _previewLoading = false;
  String? _previewError;

  /// 1.0 = whole clip visible on the sliders; higher zooms into a window
  /// centered on the current playback position.
  double _zoom = 1.0;

  @override
  void initState() {
    super.initState();
    widget.library.addListener(_onChanged);
    widget.queue.addListener(_onChanged);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final path = _firstSelectedPath();
      if (path != null && mounted) {
        setState(() => _previewPath = path);
        _loadPreview(path);
      }
    });
  }

  @override
  void dispose() {
    widget.library.removeListener(_onChanged);
    widget.queue.removeListener(_onChanged);
    _startController.dispose();
    _endController.dispose();
    super.dispose();
  }

  String? _firstSelectedPath() {
    for (final path in widget.library.files) {
      if (widget.library.selected.contains(path)) return path;
    }
    return null;
  }

  void _onChanged() {
    final newPreviewPath = _firstSelectedPath();
    if (newPreviewPath != _previewPath) {
      setState(() {
        _previewPath = newPreviewPath;
        _previewDuration = null;
        _previewError = null;
        _playerPosition = Duration.zero;
        _zoom = 1.0;
      });
      if (newPreviewPath != null) _loadPreview(newPreviewPath);
    } else {
      setState(() {});
    }
  }

  Future<void> _loadPreview(String path) async {
    setState(() => _previewLoading = true);
    try {
      final info = await _ffprobeService.probe(path);
      if (!mounted || _previewPath != path) return;
      setState(() {
        _previewDuration = info.duration;
        _previewLoading = false;
        _startController.text = _formatDuration(Duration.zero);
        _endController.text = _formatDuration(info.duration);
      });
    } catch (e) {
      if (!mounted || _previewPath != path) return;
      setState(() {
        _previewError = e.toString();
        _previewLoading = false;
      });
    }
  }

  static String _formatDuration(Duration d) {
    final hours = d.inHours;
    final minutes = d.inMinutes.remainder(60).toString().padLeft(2, '0');
    final seconds = d.inSeconds.remainder(60).toString().padLeft(2, '0');
    final millis = d.inMilliseconds.remainder(1000).toString().padLeft(3, '0');
    final hms = hours > 0 ? '$hours:$minutes:$seconds' : '${d.inMinutes}:$seconds';
    return '$hms.$millis';
  }

  /// Accepts "ss", "mm:ss", "hh:mm:ss", each with an optional ".mmm".
  static Duration? _parseDuration(String text) {
    final trimmed = text.trim();
    final dotIndex = trimmed.lastIndexOf('.');
    var millis = 0;
    var rest = trimmed;
    if (dotIndex != -1) {
      final msText = trimmed.substring(dotIndex + 1).padRight(3, '0');
      millis = int.tryParse(msText.substring(0, 3)) ?? 0;
      rest = trimmed.substring(0, dotIndex);
    }

    final parts = rest.split(':');
    if (parts.isEmpty || parts.any((p) => p.isEmpty)) return null;
    final nums = parts.map(int.tryParse).toList();
    if (nums.any((n) => n == null)) return null;

    final base = switch (nums.length) {
      1 => Duration(seconds: nums[0]!),
      2 => Duration(minutes: nums[0]!, seconds: nums[1]!),
      3 => Duration(hours: nums[0]!, minutes: nums[1]!, seconds: nums[2]!),
      _ => null,
    };
    return base == null ? null : base + Duration(milliseconds: millis);
  }

  /// The time window currently shown on the sliders: the whole clip at
  /// 1x, or a slice centered on the playhead once zoomed in.
  (int, int) _windowMs() {
    final totalMs = _previewDuration!.inMilliseconds;
    if (_zoom <= 1.0) return (0, totalMs);
    final windowMs = (totalMs / _zoom).clamp(200, totalMs).round();
    final maxStart = (totalMs - windowMs).clamp(0, totalMs);
    final start = (_playerPosition.inMilliseconds - windowMs ~/ 2)
        .clamp(0, maxStart);
    return (start, start + windowMs);
  }

  void _zoomBy(double factor) {
    setState(() => _zoom = (_zoom * factor).clamp(1.0, 500.0));
  }

  void _setStartToPlayhead() {
    setState(() {
      _startController.text = _formatDuration(_playerPosition);
    });
  }

  void _setEndToPlayhead() {
    setState(() {
      _endController.text = _formatDuration(_playerPosition);
    });
  }

  /// Builds jobs for whatever's selected (if anything) and starts the
  /// shared queue right away -- no separate "add to queue" step.
  ///
  /// The end time is set against the previewed clip's own length; other
  /// selected files (which may be a different length) get the same
  /// "how much comes off the end" offset instead of that same absolute
  /// timestamp, so a short and a long clip both get trimmed relative to
  /// their own end, not to the preview clip's end point.
  Future<void> _trimAndStart() async {
    final selected = widget.library.selected.toList();
    final start = _parseDuration(_startController.text);
    final end = _parseDuration(_endController.text);

    if (selected.isNotEmpty &&
        start != null &&
        end != null &&
        _previewDuration != null) {
      final endOffsetFromEnd = _previewDuration! - end;
      setState(() => _isAddingFiles = true);
      try {
        for (final path in selected) {
          try {
            final job = await _controller.buildJob(
              inputPath: path,
              start: start,
              endOffsetFromEnd: endOffsetFromEnd,
              outputDir: _outputDir,
            );
            widget.queue.addJob(job);
            if (mounted) setState(() {});
          } catch (e) {
            if (mounted) {
              setState(() => _skippedFiles
                  .add(SkippedFile(path: path, reason: e.toString())));
            }
          }
        }
      } finally {
        if (mounted) setState(() => _isAddingFiles = false);
      }
    }
    if (mounted) widget.queue.start();
  }

  @override
  Widget build(BuildContext context) {
    final hasQueuedJobs =
        widget.queue.jobs.any((j) => j.status == JobStatus.queued);
    final selectedCount = widget.library.selected.length;
    final start = _parseDuration(_startController.text);
    final end = _parseDuration(_endController.text);
    final timesValid = start != null && end != null && end > start;

    return Scaffold(
      appBar: AppBar(title: const Text('ClipKit — Trim')),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SizedBox(
              width: 240,
              child: MediaLibraryPanel(library: widget.library),
            ),
            const VerticalDivider(width: 24),
            Expanded(
              flex: 3,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(child: _buildPreviewArea()),
                  if (_previewDuration != null) ...[
                    const SizedBox(height: 4),
                    _buildTransportRow(),
                    const SizedBox(height: 4),
                    _buildPositionSlider(),
                    const SizedBox(height: 4),
                    _buildRangeSlider(start, end),
                  ],
                ],
              ),
            ),
            const VerticalDivider(width: 24),
            Expanded(
              flex: 2,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(
                    flex: 3,
                    child: SingleChildScrollView(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Wrap(
                            spacing: 12,
                            runSpacing: 8,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              _buildTimeField('Start', _startController),
                              IconButton(
                                tooltip: 'Set start to current position',
                                icon: const Icon(Icons.login),
                                onPressed: _previewDuration == null
                                    ? null
                                    : _setStartToPlayhead,
                              ),
                              _buildTimeField('End', _endController),
                              IconButton(
                                tooltip: 'Set end to current position',
                                icon: const Icon(Icons.logout),
                                onPressed: _previewDuration == null
                                    ? null
                                    : _setEndToPlayhead,
                              ),
                            ],
                          ),
                          if (_previewDuration != null)
                            Text(
                              'Clip length: ${_formatDuration(_previewDuration!)}',
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                          if (!timesValid)
                            Padding(
                              padding: const EdgeInsets.only(top: 4),
                              child: Text(
                                'End time must be after the start time.',
                                style: TextStyle(
                                  color: Theme.of(context).colorScheme.error,
                                ),
                              ),
                            ),
                          const SizedBox(height: 8),
                          OutputFolderPicker(
                            outputDir: _outputDir,
                            onChanged: (path) =>
                                setState(() => _outputDir = path),
                          ),
                          const SizedBox(height: 8),
                          SkippedFilesList(
                            skippedFiles: _skippedFiles,
                            onClear: () => setState(_skippedFiles.clear),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const Divider(height: 24),
                  Expanded(flex: 2, child: _buildQueueArea()),
                  const SizedBox(height: 8),
                  if (selectedCount == 0 && !hasQueuedJobs)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 4),
                      child: Text(
                        'Check a file in the list on the left first.',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ),
                  Row(
                    children: [
                      if (widget.queue.hasFinishedJobs) ...[
                        OutlinedButton(
                          onPressed: widget.queue.clearFinished,
                          child: const Text('Clear finished'),
                        ),
                        const SizedBox(width: 8),
                      ],
                      Expanded(
                        child: FilledButton(
                          onPressed: ((selectedCount > 0 && timesValid) ||
                                      hasQueuedJobs) &&
                                  !_isAddingFiles &&
                                  !widget.queue.isRunning
                              ? _trimAndStart
                              : null,
                          child: Text(
                            widget.queue.isRunning
                                ? 'Processing…'
                                : _isAddingFiles
                                    ? 'Preparing…'
                                    : selectedCount > 0
                                        ? 'Trim $selectedCount video(s)'
                                        : 'Start',
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildTransportRow() {
    return Row(
      children: [
        IconButton(
          icon: Icon(_playerPlaying ? Icons.pause : Icons.play_arrow),
          onPressed: _playerController.playPause,
        ),
        Text(
          '${_formatDuration(_playerPosition)} / '
          '${_formatDuration(_previewDuration ?? Duration.zero)}',
          style: Theme.of(context).textTheme.bodySmall,
        ),
        const Spacer(),
        Text('Zoom', style: Theme.of(context).textTheme.bodySmall),
        IconButton(
          icon: const Icon(Icons.zoom_out),
          tooltip: 'Zoom out',
          onPressed: () => _zoomBy(0.5),
        ),
        IconButton(
          icon: const Icon(Icons.zoom_in),
          tooltip: 'Zoom in',
          onPressed: () => _zoomBy(2),
        ),
      ],
    );
  }

  Widget _buildPositionSlider() {
    final (windowStart, windowEnd) = _windowMs();
    final posMs =
        _playerPosition.inMilliseconds.toDouble().clamp(windowStart.toDouble(), windowEnd.toDouble());

    return Slider(
      min: windowStart.toDouble(),
      max: windowEnd.toDouble(),
      value: posMs,
      label: _formatDuration(Duration(milliseconds: posMs.round())),
      onChanged: (v) =>
          _playerController.seek(Duration(milliseconds: v.round())),
    );
  }

  /// How close (in screen pixels, not milliseconds) a dragged handle
  /// needs to get to the playhead before it snaps there. Fixed in
  /// pixels so the mouse always has to get visually close to the
  /// playhead: zoomed out, each pixel covers more time, so this radius
  /// covers more ms (an easy target that's still a small slice of a
  /// long clip); zoomed in, it covers very little time (the millisecond
  /// precision stays precise, not swallowed by a wide snap zone).
  static const _snapRadiusPx = 10.0;

  double _snapToPlayhead(double valueMs, int windowStart, int windowEnd,
      double trackWidthPx) {
    final playheadMs = _playerPosition.inMilliseconds;
    if (playheadMs < windowStart || playheadMs > windowEnd) return valueMs;
    if (trackWidthPx <= 0) return valueMs;

    final msPerPixel = (windowEnd - windowStart) / trackWidthPx;
    final snapRadiusMs = _snapRadiusPx * msPerPixel;
    return (valueMs - playheadMs).abs() <= snapRadiusMs
        ? playheadMs.toDouble()
        : valueMs;
  }

  Widget _buildRangeSlider(Duration? start, Duration? end) {
    final (windowStart, windowEnd) = _windowMs();
    final values = RangeValues(
      (start ?? Duration.zero)
          .inMilliseconds
          .toDouble()
          .clamp(windowStart.toDouble(), windowEnd.toDouble()),
      (end ?? _previewDuration!)
          .inMilliseconds
          .toDouble()
          .clamp(windowStart.toDouble(), windowEnd.toDouble()),
    );

    return LayoutBuilder(
      builder: (context, constraints) {
        return RangeSlider(
          min: windowStart.toDouble(),
          max: windowEnd.toDouble(),
          values: values,
          labels: RangeLabels(
            _formatDuration(Duration(milliseconds: values.start.round())),
            _formatDuration(Duration(milliseconds: values.end.round())),
          ),
          onChanged: (v) {
            final start = _snapToPlayhead(
                v.start, windowStart, windowEnd, constraints.maxWidth);
            final end = _snapToPlayhead(
                v.end, windowStart, windowEnd, constraints.maxWidth);
            setState(() {
              _startController.text =
                  _formatDuration(Duration(milliseconds: start.round()));
              _endController.text =
                  _formatDuration(Duration(milliseconds: end.round()));
            });
          },
        );
      },
    );
  }

  Widget _buildTimeField(String label, TextEditingController controller) {
    return SizedBox(
      width: 110,
      child: TextField(
        controller: controller,
        decoration: InputDecoration(labelText: '$label (mm:ss.ms)'),
        onChanged: (_) => setState(() {}),
      ),
    );
  }

  Widget _buildPreviewArea() {
    if (_previewPath == null) {
      return Center(
        child: Text(
          'Check a file in the list on the left first.',
          style: Theme.of(context).textTheme.titleMedium,
          textAlign: TextAlign.center,
        ),
      );
    }
    if (_previewLoading) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_previewError != null) {
      return Center(
        child: Text(
          'No preview: $_previewError',
          style: Theme.of(context).textTheme.bodySmall,
        ),
      );
    }
    final otherCount = widget.library.selected.length - 1;
    return Column(
      children: [
        Expanded(
          child: ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: TrimPlayer(
              key: ValueKey(_previewPath),
              path: _previewPath!,
              controller: _playerController,
              onDurationKnown: (d) {
                if (_previewDuration == null && mounted) {
                  setState(() => _previewDuration = d);
                }
              },
              onPositionChanged: (p) {
                if (mounted) setState(() => _playerPosition = p);
              },
              onPlayingChanged: (playing) {
                if (mounted) setState(() => _playerPlaying = playing);
              },
            ),
          ),
        ),
        if (otherCount > 0)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(
              'This start/end also applies to $otherCount other '
              'selected file${otherCount == 1 ? '' : 's'}.',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ),
      ],
    );
  }

  Widget _buildQueueArea() {
    if (widget.queue.jobs.isEmpty) {
      return Center(
        child: Text(
          'Nothing queued yet',
          style: Theme.of(context).textTheme.titleMedium,
        ),
      );
    }

    return ReorderableListView.builder(
      buildDefaultDragHandles: false,
      onReorderItem: widget.queue.reorder,
      itemCount: widget.queue.jobs.length,
      itemBuilder: (context, index) {
        final job = widget.queue.jobs[index];
        return JobListTile(
          key: ValueKey(job.id),
          job: job,
          index: index,
          onCancel: () => widget.queue.cancelJob(job),
        );
      },
    );
  }
}
