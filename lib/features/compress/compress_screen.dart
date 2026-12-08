import 'package:flutter/material.dart';

import '../../core/library/media_library.dart';
import '../../core/models/compress_preset.dart';
import '../../core/models/downscale_option.dart';
import '../../core/models/job_status.dart';
import '../../core/models/skipped_file.dart';
import '../../core/queue/job_queue.dart';
import '../shared/job_list_tile.dart';
import '../shared/media_library_panel.dart';
import '../shared/output_folder_picker.dart';
import '../shared/skipped_files_list.dart';
import 'compress_controller.dart';

/// Compress tool: quality presets or a target-size-in-MB mode, with
/// optional downscale. Works off the shared file library.
class CompressScreen extends StatefulWidget {
  final MediaLibrary library;
  final JobQueue queue;

  const CompressScreen({
    super.key,
    required this.library,
    required this.queue,
  });

  @override
  State<CompressScreen> createState() => _CompressScreenState();
}

class _CompressScreenState extends State<CompressScreen> {
  final _controller = CompressController();
  final _targetSizeTextController = TextEditingController(text: '25');

  CompressPreset _preset = CompressPreset.medium;
  DownscaleOption _downscale = DownscaleOption.original;
  bool _useTargetSize = false;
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
    _targetSizeTextController.dispose();
    super.dispose();
  }

  void _onChanged() => setState(() {});

  Future<void> _addSelectedToQueue() async {
    final selected = widget.library.selected.toList();
    if (selected.isEmpty) return;

    setState(() => _isAddingFiles = true);
    final targetSizeMb = double.tryParse(_targetSizeTextController.text);

    for (final path in selected) {
      try {
        final job = await _controller.buildJob(
          inputPath: path,
          preset: _useTargetSize ? null : _preset,
          targetSizeMb: _useTargetSize ? targetSizeMb : null,
          downscale: _downscale,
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
      appBar: AppBar(title: const Text('ClipKit — Compress')),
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
                  _buildModeRow(),
                  const SizedBox(height: 8),
                  _buildDownscaleAndTipsRow(),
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
                            widget.queue.isRunning ? 'Compressing…' : 'Start',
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

  Widget _buildModeRow() {
    return Wrap(
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: 8,
      children: [
        ChoiceChip(
          label: const Text('Quality preset'),
          selected: !_useTargetSize,
          onSelected: (_) => setState(() => _useTargetSize = false),
        ),
        ChoiceChip(
          label: const Text('Target size'),
          selected: _useTargetSize,
          onSelected: (_) => setState(() => _useTargetSize = true),
        ),
        if (!_useTargetSize)
          DropdownButton<CompressPreset>(
            value: _preset,
            items: CompressPreset.values
                .map((p) => DropdownMenuItem(value: p, child: Text(p.label)))
                .toList(),
            onChanged: (v) => setState(() => _preset = v!),
          )
        else
          SizedBox(
            width: 100,
            child: TextField(
              controller: _targetSizeTextController,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              decoration: const InputDecoration(suffixText: 'MB'),
            ),
          ),
      ],
    );
  }

  Widget _buildDownscaleAndTipsRow() {
    return Row(
      children: [
        DropdownButton<DownscaleOption>(
          value: _downscale,
          items: DownscaleOption.values
              .map((d) => DropdownMenuItem(value: d, child: Text(d.label)))
              .toList(),
          onChanged: (v) => setState(() => _downscale = v!),
        ),
        const SizedBox(width: 16),
        Expanded(
          child: Text(
            'Tip: lower resolution and a smaller target size shrink the '
            'file most; a higher quality preset number keeps more detail '
            'but makes a bigger file.',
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
