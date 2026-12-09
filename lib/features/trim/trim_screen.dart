import 'dart:io';

import 'package:flutter/material.dart';

import '../../core/ffmpeg/ffprobe_service.dart';
import '../../core/ffmpeg/thumbnail_service.dart';
import '../../core/library/media_library.dart';
import '../../core/models/job_status.dart';
import '../../core/models/skipped_file.dart';
import '../../core/queue/job_queue.dart';
import '../shared/job_list_tile.dart';
import '../shared/media_library_panel.dart';
import '../shared/output_folder_picker.dart';
import '../shared/skipped_files_list.dart';
import 'trim_controller.dart';

/// Trim tool: cut a clip down to [start, end) with a plain stream copy
/// (fast, no quality loss). The same start/end applies to every selected
/// file, same as Crop's single rect. Works off the shared file library.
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
  final _thumbnailService = ThumbnailService();

  final _startController = TextEditingController(text: '0:00');
  final _endController = TextEditingController(text: '0:00');

  String? _outputDir;
  bool _isAddingFiles = false;
  final List<SkippedFile> _skippedFiles = [];

  String? _previewPath;
  File? _previewThumbnail;
  Duration? _previewDuration;
  bool _previewLoading = false;
  String? _previewError;

  @override
  void initState() {
    super.initState();
    widget.library.addListener(_onChanged);
    widget.queue.addListener(_onChanged);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final path = _firstSelectedPath();
      if (path != null && mounted) {
        _previewPath = path;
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
      _previewPath = newPreviewPath;
      _previewThumbnail = null;
      _previewDuration = null;
      _previewError = null;
      if (newPreviewPath != null) _loadPreview(newPreviewPath);
    }
    setState(() {});
  }

  Future<void> _loadPreview(String path) async {
    setState(() => _previewLoading = true);
    try {
      final info = await _ffprobeService.probe(path);
      final thumb =
          await _thumbnailService.extractFrame(path, duration: info.duration);
      if (!mounted || _previewPath != path) return;
      setState(() {
        _previewDuration = info.duration;
        _previewThumbnail = thumb;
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
    return hours > 0 ? '$hours:$minutes:$seconds' : '${d.inMinutes}:$seconds';
  }

  /// Accepts "ss", "mm:ss" or "hh:mm:ss" (plain seconds too, e.g. "90").
  static Duration? _parseDuration(String text) {
    final parts = text.trim().split(':');
    if (parts.isEmpty || parts.any((p) => p.isEmpty)) return null;
    final nums = parts.map(int.tryParse).toList();
    if (nums.any((n) => n == null)) return null;

    return switch (nums.length) {
      1 => Duration(seconds: nums[0]!),
      2 => Duration(minutes: nums[0]!, seconds: nums[1]!),
      3 => Duration(hours: nums[0]!, minutes: nums[1]!, seconds: nums[2]!),
      _ => null,
    };
  }

  /// Builds jobs for whatever's selected (if anything) and starts the
  /// shared queue right away -- no separate "add to queue" step.
  Future<void> _trimAndStart() async {
    final selected = widget.library.selected.toList();
    final start = _parseDuration(_startController.text);
    final end = _parseDuration(_endController.text);

    if (selected.isNotEmpty && start != null && end != null) {
      setState(() => _isAddingFiles = true);
      try {
        for (final path in selected) {
          try {
            final job = await _controller.buildJob(
              inputPath: path,
              start: start,
              end: end,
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
              width: 280,
              child: MediaLibraryPanel(library: widget.library),
            ),
            const VerticalDivider(width: 32),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(
                    flex: 3,
                    child: SingleChildScrollView(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          _buildPreviewArea(),
                          const SizedBox(height: 8),
                          if (_previewDuration != null &&
                              _previewDuration!.inSeconds > 0)
                            _buildRangeSlider(start, end),
                          const SizedBox(height: 8),
                          Wrap(
                            spacing: 16,
                            runSpacing: 8,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              _buildTimeField('Start', _startController),
                              _buildTimeField('End', _endController),
                              if (_previewDuration != null)
                                Text(
                                  'Clip length: '
                                  '${_formatDuration(_previewDuration!)}',
                                  style: Theme.of(context)
                                      .textTheme
                                      .bodySmall,
                                ),
                            ],
                          ),
                          if (!timesValid)
                            Padding(
                              padding: const EdgeInsets.only(top: 4),
                              child: Text(
                                'End time must be after the start time '
                                '(mm:ss or hh:mm:ss).',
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

  Widget _buildRangeSlider(Duration? start, Duration? end) {
    final maxSeconds = _previewDuration!.inSeconds.toDouble();
    final values = RangeValues(
      (start ?? Duration.zero).inSeconds.toDouble().clamp(0, maxSeconds),
      (end ?? _previewDuration!).inSeconds.toDouble().clamp(0, maxSeconds),
    );

    return RangeSlider(
      min: 0,
      max: maxSeconds,
      values: values,
      labels: RangeLabels(
        _formatDuration(Duration(seconds: values.start.round())),
        _formatDuration(Duration(seconds: values.end.round())),
      ),
      onChanged: (v) {
        setState(() {
          _startController.text =
              _formatDuration(Duration(seconds: v.start.round()));
          _endController.text =
              _formatDuration(Duration(seconds: v.end.round()));
        });
      },
    );
  }

  Widget _buildTimeField(String label, TextEditingController controller) {
    return SizedBox(
      width: 120,
      child: TextField(
        controller: controller,
        decoration: InputDecoration(labelText: '$label (mm:ss)'),
        onChanged: (_) => setState(() {}),
      ),
    );
  }

  Widget _buildPreviewArea() {
    if (_previewLoading) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 24),
        child: Center(child: CircularProgressIndicator()),
      );
    }
    if (_previewError != null) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Text(
          'No preview: $_previewError',
          style: Theme.of(context).textTheme.bodySmall,
        ),
      );
    }
    if (_previewThumbnail != null) {
      final otherCount = widget.library.selected.length - 1;
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: Image.file(_previewThumbnail!, width: 320),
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
        ),
      );
    }
    return const SizedBox.shrink();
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
