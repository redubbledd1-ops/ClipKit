import 'package:flutter/material.dart';

import '../../core/models/crop_preset.dart';
import '../../core/models/job_status.dart';
import '../../core/models/skipped_file.dart';
import '../../core/queue/job_queue.dart';
import '../shared/drag_drop_zone.dart';
import '../shared/job_list_tile.dart';
import '../shared/output_folder_picker.dart';
import '../shared/skipped_files_list.dart';
import 'crop_resize_controller.dart';

/// Crop/Resize tool: aspect-ratio crop presets (or custom x/y/w/h) plus
/// an optional target width/height. No visual overlay yet — numbers only.
class CropResizeScreen extends StatefulWidget {
  const CropResizeScreen({super.key});

  @override
  State<CropResizeScreen> createState() => _CropResizeScreenState();
}

class _CropResizeScreenState extends State<CropResizeScreen> {
  final _queue = JobQueue();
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
    _queue.addListener(_onQueueChanged);
  }

  @override
  void dispose() {
    _queue.removeListener(_onQueueChanged);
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

  void _onQueueChanged() => setState(() {});

  Future<void> _handleFilesDropped(List<String> paths) async {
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

    for (final path in paths) {
      try {
        final job = await _controller.buildJob(
          inputPath: path,
          cropPreset: _cropPreset,
          customCrop: customCrop,
          resizeWidth: resizeWidth,
          resizeHeight: resizeHeight,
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
      appBar: AppBar(title: const Text('ClipKit — Crop / Resize')),
      body: Padding(
        padding: const EdgeInsets.all(16),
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
                    child: Text(_queue.isRunning ? 'Processing…' : 'Start'),
                  ),
                ),
              ],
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
    return Row(
      children: [
        _numberField('X', _cropXController),
        const SizedBox(width: 8),
        _numberField('Y', _cropYController),
        const SizedBox(width: 8),
        _numberField('Width', _cropWController),
        const SizedBox(width: 8),
        _numberField('Height', _cropHController),
      ],
    );
  }

  Widget _buildResizeRow() {
    return Row(
      children: [
        Checkbox(
          value: _resizeEnabled,
          onChanged: (v) => setState(() => _resizeEnabled = v!),
        ),
        const Text('Resize to: '),
        const SizedBox(width: 8),
        _numberField('Width', _resizeWController, enabled: _resizeEnabled),
        const SizedBox(width: 8),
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
