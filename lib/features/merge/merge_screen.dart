import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;

import '../../core/models/job_status.dart';
import '../../core/queue/job_queue.dart';
import '../shared/drag_drop_zone.dart';
import '../shared/job_list_tile.dart';
import '../shared/output_folder_picker.dart';
import 'merge_controller.dart';

/// Merge tool: drop files, reorder them, then add the ordered set as one
/// job to the queue. Same codec/resolution across clips -> lossless
/// concat demuxer; otherwise scale/pad + re-encode via the concat filter.
class MergeScreen extends StatefulWidget {
  const MergeScreen({super.key});

  @override
  State<MergeScreen> createState() => _MergeScreenState();
}

class _MergeScreenState extends State<MergeScreen> {
  final _queue = JobQueue();
  final _controller = MergeController();
  final _fileNameController = TextEditingController(text: 'merged');

  final List<String> _pendingFiles = [];
  String? _outputDir;
  bool _isBuildingJob = false;
  String? _mergeError;

  @override
  void initState() {
    super.initState();
    _queue.addListener(_onQueueChanged);
  }

  @override
  void dispose() {
    _queue.removeListener(_onQueueChanged);
    _fileNameController.dispose();
    super.dispose();
  }

  void _onQueueChanged() => setState(() {});

  void _handleFilesDropped(List<String> paths) {
    setState(() => _pendingFiles.addAll(paths));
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
            const SizedBox(height: 16),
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

    return ReorderableListView.builder(
      itemCount: _pendingFiles.length,
      onReorderItem: _reorder,
      itemBuilder: (context, index) {
        final path = _pendingFiles[index];
        return ListTile(
          key: ValueKey(path + index.toString()),
          leading: Text('${index + 1}'),
          title: Text(p.basename(path)),
          trailing: IconButton(
            icon: const Icon(Icons.close),
            onPressed: () => _removeFile(index),
          ),
        );
      },
    );
  }
}
