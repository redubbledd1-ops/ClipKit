import 'package:flutter/material.dart';

import '../../core/models/convert_target.dart';
import '../../core/models/job_status.dart';
import '../../core/models/skipped_file.dart';
import '../../core/queue/job_queue.dart';
import '../shared/drag_drop_zone.dart';
import '../shared/job_list_tile.dart';
import '../shared/output_folder_picker.dart';
import '../shared/skipped_files_list.dart';
import 'convert_controller.dart';

/// Batch convert tool: drag & drop files -> queue -> start.
class ConvertScreen extends StatefulWidget {
  const ConvertScreen({super.key});

  @override
  State<ConvertScreen> createState() => _ConvertScreenState();
}

class _ConvertScreenState extends State<ConvertScreen> {
  final _queue = JobQueue();
  final _controller = ConvertController();

  ConvertTarget _target = ConvertTarget.mp4;
  bool _losslessIfPossible = true;
  String? _outputDir;
  bool _isAddingFiles = false;
  final List<SkippedFile> _skippedFiles = [];

  @override
  void initState() {
    super.initState();
    _queue.addListener(_onQueueChanged);
  }

  @override
  void dispose() {
    _queue.removeListener(_onQueueChanged);
    super.dispose();
  }

  void _onQueueChanged() => setState(() {});

  Future<void> _handleFilesDropped(List<String> paths) async {
    setState(() => _isAddingFiles = true);
    for (final path in paths) {
      try {
        final job = await _controller.buildJob(
          inputPath: path,
          target: _target,
          losslessIfPossible: _losslessIfPossible,
          outputDir: _outputDir,
        );
        _queue.addJob(job);
      } catch (e) {
        _skippedFiles.add(SkippedFile(path: path, reason: e.toString()));
      }
    }
    if (mounted) setState(() => _isAddingFiles = false);
  }

  @override
  Widget build(BuildContext context) {
    final hasQueuedJobs =
        _queue.jobs.any((j) => j.status == JobStatus.queued);

    return Scaffold(
      appBar: AppBar(title: const Text('ClipKit — Convert')),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _buildOptionsRow(),
            const SizedBox(height: 8),
            OutputFolderPicker(
              outputDir: _outputDir,
              onChanged: (path) => setState(() => _outputDir = path),
            ),
            const SizedBox(height: 16),
            SkippedFilesList(
              skippedFiles: _skippedFiles,
              onClear: () => setState(_skippedFiles.clear),
            ),
            Expanded(
              child: DragDropZone(
                onFilesDropped: _handleFilesDropped,
                child: _buildQueueArea(),
              ),
            ),
            const SizedBox(height: 16),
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
                    child: Text(_queue.isRunning ? 'Converting…' : 'Start'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildOptionsRow() {
    return Row(
      children: [
        DropdownButton<ConvertTarget>(
          value: _target,
          items: ConvertTarget.values
              .map((t) => DropdownMenuItem(value: t, child: Text(t.label)))
              .toList(),
          onChanged: (t) => setState(() => _target = t!),
        ),
        const SizedBox(width: 16),
        if (!_target.isAudioOnly)
          Row(
            children: [
              Checkbox(
                value: _losslessIfPossible,
                onChanged: (v) => setState(() => _losslessIfPossible = v!),
              ),
              const Text('Lossless when possible'),
            ],
          ),
      ],
    );
  }

  Widget _buildQueueArea() {
    if (_queue.jobs.isEmpty) {
      return Center(
        child: Text(
          _isAddingFiles ? 'Reading file info…' : 'Drag & drop files here',
          style: Theme.of(context).textTheme.titleMedium,
        ),
      );
    }

    return ReorderableListView.builder(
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
    );
  }
}
