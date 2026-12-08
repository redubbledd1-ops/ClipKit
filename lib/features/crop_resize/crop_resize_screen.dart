import 'package:flutter/material.dart';

import '../../core/library/media_library.dart';
import '../../core/models/crop_preset.dart';
import '../../core/models/job_status.dart';
import '../../core/models/skipped_file.dart';
import '../../core/queue/job_queue.dart';
import '../shared/job_list_tile.dart';
import '../shared/media_library_panel.dart';
import '../shared/output_folder_picker.dart';
import '../shared/skipped_files_list.dart';
import 'crop_resize_controller.dart';

/// Crop/Resize tool: aspect-ratio crop presets (or custom x/y/w/h) plus
/// an optional target width/height. No visual overlay yet — numbers only.
/// Works off the shared file library.
class CropResizeScreen extends StatefulWidget {
  final MediaLibrary library;
  final JobQueue queue;

  const CropResizeScreen({
    super.key,
    required this.library,
    required this.queue,
  });

  @override
  State<CropResizeScreen> createState() => _CropResizeScreenState();
}

class _CropResizeScreenState extends State<CropResizeScreen> {
  final _controller = CropResizeController();

  final _cropXController = TextEditingController(text: '0');
  final _cropYController = TextEditingController(text: '0');
  final _cropWController = TextEditingController(text: '1920');
  final _cropHController = TextEditingController(text: '1080');
  final _resizeWController = TextEditingController();
  final _resizeHController = TextEditingController();

  CropPreset _cropPreset = CropPreset.none;
  bool _resizeEnabled = false;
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
    for (final c in [
      _cropXController,
      _cropYController,
      _cropWController,
      _cropHController,
      _resizeWController,
      _resizeHController,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  void _onChanged() => setState(() {});

  Future<void> _addSelectedToQueue() async {
    final selected = widget.library.selected.toList();
    if (selected.isEmpty) return;

    setState(() => _isAddingFiles = true);

    final customCrop = _cropPreset == CropPreset.custom
        ? CropRect(
            x: int.tryParse(_cropXController.text) ?? 0,
            y: int.tryParse(_cropYController.text) ?? 0,
            width: int.tryParse(_cropWController.text) ?? 0,
            height: int.tryParse(_cropHController.text) ?? 0,
          )
        : null;
    final resizeWidth =
        _resizeEnabled ? int.tryParse(_resizeWController.text) : null;
    final resizeHeight =
        _resizeEnabled ? int.tryParse(_resizeHController.text) : null;

    for (final path in selected) {
      try {
        final job = await _controller.buildJob(
          inputPath: path,
          cropPreset: _cropPreset,
          customCrop: customCrop,
          resizeWidth: resizeWidth,
          resizeHeight: resizeHeight,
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
      appBar: AppBar(title: const Text('ClipKit — Crop / Resize')),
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
                  _buildCropRow(),
                  if (_cropPreset == CropPreset.custom) ...[
                    const SizedBox(height: 8),
                    _buildCustomCropFields(),
                  ],
                  const SizedBox(height: 8),
                  _buildResizeRow(),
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
                            widget.queue.isRunning ? 'Processing…' : 'Start',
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

  Widget _buildCropRow() {
    return Row(
      children: [
        const Text('Crop: '),
        const SizedBox(width: 8),
        DropdownButton<CropPreset>(
          value: _cropPreset,
          items: CropPreset.values
              .map((c) => DropdownMenuItem(value: c, child: Text(c.label)))
              .toList(),
          onChanged: (v) => setState(() => _cropPreset = v!),
        ),
      ],
    );
  }

  Widget _buildCustomCropFields() {
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        _numberField('X', _cropXController),
        _numberField('Y', _cropYController),
        _numberField('Width', _cropWController),
        _numberField('Height', _cropHController),
      ],
    );
  }

  Widget _buildResizeRow() {
    return Wrap(
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: 8,
      runSpacing: 8,
      children: [
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Checkbox(
              value: _resizeEnabled,
              onChanged: (v) => setState(() => _resizeEnabled = v!),
            ),
            const Text('Resize to: '),
          ],
        ),
        _numberField('Width', _resizeWController, enabled: _resizeEnabled),
        _numberField('Height', _resizeHController, enabled: _resizeEnabled),
      ],
    );
  }

  Widget _numberField(
    String label,
    TextEditingController controller, {
    bool enabled = true,
  }) {
    return SizedBox(
      width: 90,
      child: TextField(
        controller: controller,
        enabled: enabled,
        keyboardType: TextInputType.number,
        decoration: InputDecoration(labelText: label),
      ),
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
