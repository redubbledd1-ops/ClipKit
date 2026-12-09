import 'dart:io';

import 'package:flutter/material.dart';

import '../../core/ffmpeg/ffprobe_service.dart';
import '../../core/ffmpeg/thumbnail_service.dart';
import '../../core/library/media_library.dart';
import '../../core/models/job_status.dart';
import '../../core/queue/job_queue.dart';
import '../shared/drag_drop_zone.dart';
import '../shared/job_list_tile.dart';
import '../shared/output_folder_picker.dart';
import 'merge_controller.dart';
import 'merge_timeline.dart';

/// Merge tool: drop files onto a timeline (order left-to-right, scroll to
/// zoom), then add the ordered set as one job to the queue. Same
/// codec/resolution across clips -> lossless concat demuxer; otherwise
/// scale/pad + re-encode via the concat filter. Can also pull in whatever
/// is currently selected in the shared library (off by default, so
/// switching tabs doesn't silently stage a merge).
class MergeScreen extends StatefulWidget {
  final MediaLibrary library;

  const MergeScreen({super.key, required this.library});

  @override
  State<MergeScreen> createState() => _MergeScreenState();
}

class _MergeScreenState extends State<MergeScreen> {
  final _queue = JobQueue();
  final _controller = MergeController();
  final _ffprobeService = FfprobeService();
  final _thumbnailService = ThumbnailService();
  final _fileNameController = TextEditingController(text: 'merged');

  final List<String> _pendingFiles = [];
  final Map<String, Duration> _durations = {};
  final Map<String, File> _thumbnails = {};
  bool _useSelectedFiles = false;
  String? _outputDir;
  bool _isBuildingJob = false;
  String? _mergeError;

  @override
  void initState() {
    super.initState();
    _queue.addListener(_onQueueChanged);
    widget.library.addListener(_onLibraryChanged);
  }

  @override
  void dispose() {
    _queue.removeListener(_onQueueChanged);
    widget.library.removeListener(_onLibraryChanged);
    _fileNameController.dispose();
    super.dispose();
  }

  void _onQueueChanged() => setState(() {});

  void _onLibraryChanged() {
    if (!_useSelectedFiles) return;
    setState(_syncFromLibrarySelection);
  }

  /// Adds newly selected files (in library order) to the end of the
  /// timeline, and drops ones that got deselected elsewhere, while
  /// leaving the order of files already on the timeline untouched.
  void _syncFromLibrarySelection() {
    for (final path in widget.library.files) {
      if (widget.library.selected.contains(path) &&
          !_pendingFiles.contains(path)) {
        _pendingFiles.add(path);
        _probeDuration(path);
        _loadThumbnail(path);
      }
    }
    // Only drop files that came from the library and got deselected there;
    // leave files the user dropped directly onto this screen alone.
    _pendingFiles.removeWhere((path) =>
        widget.library.files.contains(path) &&
        !widget.library.selected.contains(path));
  }

  void _handleFilesDropped(List<String> paths) {
    setState(() => _pendingFiles.addAll(paths));
    for (final path in paths) {
      _probeDuration(path);
      _loadThumbnail(path);
    }
  }

  Future<void> _probeDuration(String path) async {
    try {
      final info = await _ffprobeService.probe(path);
      if (!mounted) return;
      setState(() => _durations[path] = info.duration);
    } catch (_) {
      // Timeline falls back to a placeholder width; the real error (if
      // any) surfaces when building the merge job.
    }
  }

  Future<void> _loadThumbnail(String path) async {
    try {
      final thumb = await _thumbnailService.extractFrame(path);
      if (!mounted) return;
      setState(() => _thumbnails[path] = thumb);
    } catch (_) {
      // Timeline falls back to a plain color block; not fatal.
    }
  }

  void _removeFile(int index) {
    setState(() => _pendingFiles.removeAt(index));
  }

  void _reorder(int oldIndex, int newIndex) {
    setState(() {
      final item = _pendingFiles.removeAt(oldIndex);
      _pendingFiles.insert(newIndex, item);
    });
  }

  Future<void> _addMergeJobToQueue() async {
    setState(() {
      _isBuildingJob = true;
      _mergeError = null;
    });
    try {
      final job = await _controller.buildJob(
        inputPaths: List.of(_pendingFiles),
        outputFileName: _fileNameController.text,
        outputDir: _outputDir,
      );
      _queue.addJob(job);
      setState(() => _pendingFiles.clear());
    } catch (e) {
      setState(() => _mergeError = e.toString());
    } finally {
      if (mounted) setState(() => _isBuildingJob = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final hasQueuedJobs =
        _queue.jobs.any((j) => j.status == JobStatus.queued);
    final canAddToQueue = _pendingFiles.length >= 2 && !_isBuildingJob;

    return Scaffold(
      appBar: AppBar(title: const Text('ClipKit — Merge')),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _fileNameController,
                    decoration: const InputDecoration(
                      labelText: 'Output file name',
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            OutputFolderPicker(
              outputDir: _outputDir,
              onChanged: (path) => setState(() => _outputDir = path),
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Checkbox(
                  value: _useSelectedFiles,
                  onChanged: (v) => setState(() {
                    _useSelectedFiles = v!;
                    if (_useSelectedFiles) _syncFromLibrarySelection();
                  }),
                ),
                const Flexible(
                  child: Text(
                    'Use the files currently selected in the library',
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            if (_mergeError != null) _buildMergeErrorBanner(),
            Expanded(
              child: DragDropZone(
                onFilesDropped: _handleFilesDropped,
                child: _buildPendingFilesArea(),
              ),
            ),
            const SizedBox(height: 8),
            FilledButton(
              onPressed: canAddToQueue ? _addMergeJobToQueue : null,
              child: const Text('Add to queue'),
            ),
            const Divider(height: 32),
            SizedBox(
              height: 120,
              child: _queue.jobs.isEmpty
                  ? const Center(child: Text('No merge jobs queued yet'))
                  : ReorderableListView.builder(
                      buildDefaultDragHandles: false,
                      onReorderItem: _queue.reorder,
                      itemCount: _queue.jobs.length,
                      itemBuilder: (context, index) {
                        final job = _queue.jobs[index];
                        return JobListTile(
                          key: ValueKey(job.id),
                          job: job,
                          index: index,
                          onCancel: () => _queue.cancelJob(job),
                        );
                      },
                    ),
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                if (_queue.hasFinishedJobs) ...[
                  OutlinedButton(
                    onPressed: _queue.clearFinished,
                    child: const Text('Clear finished'),
                  ),
                  const SizedBox(width: 8),
                ],
                Expanded(
                  child: FilledButton(
                    onPressed: (!_queue.isRunning && hasQueuedJobs)
                        ? _queue.start
                        : null,
                    child: Text(_queue.isRunning ? 'Merging…' : 'Start'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildMergeErrorBanner() {
    final errorColor = Theme.of(context).colorScheme.error;
    return Card(
      color: errorColor.withValues(alpha: 0.08),
      margin: const EdgeInsets.only(bottom: 8),
      child: Padding(
        padding: const EdgeInsets.all(8),
        child: Row(
          children: [
            Icon(Icons.error_outline, color: errorColor, size: 18),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                'Could not build merge job: $_mergeError',
                style: TextStyle(color: errorColor),
              ),
            ),
            TextButton(
              onPressed: () => setState(() => _mergeError = null),
              child: const Text('Clear'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildPendingFilesArea() {
    if (_pendingFiles.isEmpty) {
      return Center(
        child: Text(
          'Drag & drop files here, in the order you want them merged',
          style: Theme.of(context).textTheme.titleMedium,
          textAlign: TextAlign.center,
        ),
      );
    }

    return MergeTimeline(
      paths: _pendingFiles,
      durations: _durations,
      thumbnails: _thumbnails,
      onReorder: _reorder,
      onRemove: _removeFile,
    );
  }
}
