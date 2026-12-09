import 'package:flutter/material.dart';

import '../../core/library/media_library.dart';
import '../../core/models/convert_target.dart';
import '../../core/models/job_status.dart';
import '../../core/models/skipped_file.dart';
import '../../core/queue/job_queue.dart';
import '../shared/job_list_tile.dart';
import '../shared/media_library_panel.dart';
import '../shared/output_folder_picker.dart';
import '../shared/skipped_files_list.dart';
import 'convert_controller.dart';

/// Batch convert tool: pick files from the shared library, queue them.
class ConvertScreen extends StatefulWidget {
  final MediaLibrary library;
  final JobQueue queue;

  const ConvertScreen({super.key, required this.library, required this.queue});

  @override
  State<ConvertScreen> createState() => _ConvertScreenState();
}

class _ConvertScreenState extends State<ConvertScreen> {
  final _controller = ConvertController();

  bool _convertEnabled = false;
  ConvertTarget _target = ConvertTarget.mp4;
  bool _losslessIfPossible = true;
  String? _outputDir;
  bool _isAddingFiles = false;
  final List<SkippedFile> _skippedFiles = [];

  @override
  void initState() {
    super.initState();
    widget.library.addListener(_onChanged);
    widget.queue.addListener(_onChanged);
  }

  @override
  void dispose() {
    widget.library.removeListener(_onChanged);
    widget.queue.removeListener(_onChanged);
    super.dispose();
  }

  void _onChanged() => setState(() {});

  Future<void> _addSelectedToQueue() async {
    final selected = widget.library.selected.toList();
    if (selected.isEmpty) return;

    setState(() => _isAddingFiles = true);
    for (final path in selected) {
      try {
        final job = _convertEnabled
            ? await _controller.buildJob(
                inputPath: path,
                target: _target,
                losslessIfPossible: _losslessIfPossible,
                outputDir: _outputDir,
              )
            : await _controller.buildPassthroughJob(
                inputPath: path,
                outputDir: _outputDir,
              );
        widget.queue.addJob(job);
      } catch (e) {
        _skippedFiles.add(SkippedFile(path: path, reason: e.toString()));
      }
    }
    if (mounted) setState(() => _isAddingFiles = false);
  }

  @override
  Widget build(BuildContext context) {
    final hasQueuedJobs =
        widget.queue.jobs.any((j) => j.status == JobStatus.queued);
    final selectedCount = widget.library.selected.length;

    return Scaffold(
      appBar: AppBar(title: const Text('ClipKit — Convert')),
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
                  _buildOptionsRow(),
                  const SizedBox(height: 8),
                  OutputFolderPicker(
                    outputDir: _outputDir,
                    onChanged: (path) => setState(() => _outputDir = path),
                  ),
                  const SizedBox(height: 8),
                  SkippedFilesList(
                    skippedFiles: _skippedFiles,
                    onClear: () => setState(_skippedFiles.clear),
                  ),
                  FilledButton.tonal(
                    onPressed: (selectedCount > 0 && !_isAddingFiles)
                        ? _addSelectedToQueue
                        : null,
                    child: Text(
                      _isAddingFiles
                          ? 'Adding…'
                          : 'Add $selectedCount to queue',
                    ),
                  ),
                  const Divider(height: 24),
                  Expanded(child: _buildQueueArea()),
                  const SizedBox(height: 8),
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
                          onPressed: (!widget.queue.isRunning && hasQueuedJobs)
                              ? widget.queue.start
                              : null,
                          child: Text(
                            widget.queue.isRunning ? 'Converting…' : 'Start',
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

  Widget _buildOptionsRow() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Checkbox(
              value: _convertEnabled,
              onChanged: (v) => setState(() => _convertEnabled = v!),
            ),
            const Flexible(
              child: Text(
                'Convert to a different format',
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
        if (!_convertEnabled)
          Padding(
            padding: const EdgeInsets.only(left: 8, bottom: 8),
            child: Text(
              'Off: files keep their own format. Just compress/crop them '
              'elsewhere without changing the file type.',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          )
        else ...[
          DropdownButton<ConvertTarget>(
            value: _target,
            items: ConvertTarget.values
                .map((t) => DropdownMenuItem(value: t, child: Text(t.label)))
                .toList(),
            onChanged: (t) => setState(() => _target = t!),
          ),
          if (!_target.isAudioOnly)
            Row(
              children: [
                Checkbox(
                  value: _losslessIfPossible,
                  onChanged: (v) => setState(() => _losslessIfPossible = v!),
                ),
                const Flexible(
                  child: Text(
                    'Lossless when possible',
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
        ],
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
