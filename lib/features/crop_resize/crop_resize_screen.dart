import 'dart:io';

import 'package:flutter/material.dart';

import '../../core/ffmpeg/ffprobe_service.dart';
import '../../core/ffmpeg/thumbnail_service.dart';
import '../../core/library/media_library.dart';
import '../../core/models/crop_preset.dart';
import '../../core/models/job_status.dart';
import '../../core/models/media_info.dart';
import '../../core/models/skipped_file.dart';
import '../../core/queue/job_queue.dart';
import '../shared/job_list_tile.dart';
import '../shared/media_library_panel.dart';
import '../shared/output_folder_picker.dart';
import '../shared/skipped_files_list.dart';
import 'crop_overlay.dart';
import 'crop_resize_controller.dart';

/// Crop/Resize tool: aspect-ratio crop presets, or a visual crop box drawn
/// over a frame of the (single) selected file. Numeric x/y/w/h fields stay
/// available/editable and are what's sent to ffmpeg either way. Works off
/// the shared file library.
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
  final _ffprobeService = FfprobeService();
  final _thumbnailService = ThumbnailService();

  final _cropXController = TextEditingController(text: '0');
  final _cropYController = TextEditingController(text: '0');
  final _cropWController = TextEditingController(text: '1920');
  final _cropHController = TextEditingController(text: '1080');
  final _resizeWController = TextEditingController();
  final _resizeHController = TextEditingController();

  CropPreset _cropPreset = CropPreset.none;
  CropRect? _customRect;
  bool _resizeEnabled = false;
  String? _outputDir;
  bool _isAddingFiles = false;
  final List<SkippedFile> _skippedFiles = [];

  String? _previewPath;
  File? _previewThumbnail;
  MediaInfo? _previewInfo;
  bool _previewLoading = false;
  String? _previewError;

  @override
  void initState() {
    super.initState();
    widget.library.addListener(_onChanged);
    widget.queue.addListener(_onChanged);
    // Pick up any file(s) already selected when this screen first mounts
    // (e.g. dropped while another tab was in front). Deferred past the
    // first frame since it's not safe to setState from initState.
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

  /// The first selected file, in library order, used as the visual crop
  /// preview even when several files are selected (the same crop rect
  /// then applies to all of them).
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
      _previewInfo = null;
      _previewError = null;
      _customRect = null;
      if (newPreviewPath != null) _loadPreview(newPreviewPath);
    }
    setState(() {});
  }

  Future<void> _loadPreview(String path) async {
    setState(() => _previewLoading = true);
    try {
      final info = await _ffprobeService.probe(path);
      if (info.width == null || info.height == null) {
        throw Exception('No video stream to preview.');
      }
      final thumb =
          await _thumbnailService.extractFrame(path, duration: info.duration);
      if (!mounted || _previewPath != path) return;
      setState(() {
        _previewInfo = info;
        _previewThumbnail = thumb;
        _previewLoading = false;
      });
    } catch (e) {
      if (!mounted || _previewPath != path) return;
      setState(() {
        _previewError = e.toString();
        _previewLoading = false;
      });
    }
  }

  CropRect _fullFrameRect(MediaInfo info) =>
      CropRect(x: 0, y: 0, width: info.width!, height: info.height!);

  /// The rect the visual box currently shows: the preset's centered crop,
  /// or the custom rect the user dragged/typed.
  CropRect _currentRectFor(MediaInfo info) {
    if (_cropPreset == CropPreset.custom) {
      return _customRect ?? _fullFrameRect(info);
    }
    final ratio = _cropPreset.aspectRatio;
    if (ratio == null) return _fullFrameRect(info);
    return CropRect.centeredForAspectRatio(
      sourceWidth: info.width!,
      sourceHeight: info.height!,
      aspectRatio: ratio,
    );
  }

  void _applyRectFromOverlay(CropRect rect) {
    setState(() {
      _cropPreset = CropPreset.custom;
      _customRect = rect;
      _cropXController.text = rect.x.toString();
      _cropYController.text = rect.y.toString();
      _cropWController.text = rect.width.toString();
      _cropHController.text = rect.height.toString();
    });
  }

  void _applyRectFromFields() {
    final rect = CropRect(
      x: int.tryParse(_cropXController.text) ?? 0,
      y: int.tryParse(_cropYController.text) ?? 0,
      width: int.tryParse(_cropWController.text) ?? 0,
      height: int.tryParse(_cropHController.text) ?? 0,
    );
    setState(() => _customRect = rect);
  }

  /// Builds jobs for whatever's currently selected (if anything) and
  /// immediately starts the queue -- there's no separate "add" step the
  /// user has to remember to also hit "Start" after.
  Future<void> _cropAndStart() async {
    final selected = widget.library.selected.toList();
    if (selected.isNotEmpty) {
      setState(() => _isAddingFiles = true);
      try {
        await _addFilesToQueue(selected);
      } finally {
        // Always clears, even if something above threw unexpectedly --
        // otherwise the button stays disabled forever after one bad run.
        if (mounted) setState(() => _isAddingFiles = false);
      }
    }
    if (mounted) widget.queue.start();
  }

  Future<void> _addFilesToQueue(List<String> selected) async {
    final customCrop = _cropPreset == CropPreset.custom
        ? (_customRect ??
            CropRect(
              x: int.tryParse(_cropXController.text) ?? 0,
              y: int.tryParse(_cropYController.text) ?? 0,
              width: int.tryParse(_cropWController.text) ?? 0,
              height: int.tryParse(_cropHController.text) ?? 0,
            ))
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
        if (mounted) setState(() {});
      } catch (e) {
        if (mounted) {
          setState(() => _skippedFiles.add(SkippedFile(path: path, reason: e.toString())));
        }
      }
    }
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
                  Expanded(
                    flex: 3,
                    child: SingleChildScrollView(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          _buildCropRow(),
                          const SizedBox(height: 8),
                          _buildPreviewArea(),
                          if (_cropPreset == CropPreset.custom) ...[
                            const SizedBox(height: 8),
                            _buildCustomCropFields(),
                          ],
                          const SizedBox(height: 8),
                          _buildResizeRow(),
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
                          onPressed: (selectedCount > 0 || hasQueuedJobs) &&
                                  !_isAddingFiles &&
                                  !widget.queue.isRunning
                              ? _cropAndStart
                              : null,
                          child: Text(
                            widget.queue.isRunning
                                ? 'Processing…'
                                : _isAddingFiles
                                    ? 'Preparing…'
                                    : selectedCount > 0
                                        ? 'Crop $selectedCount video(s)'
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
          'No visual preview: $_previewError',
          style: Theme.of(context).textTheme.bodySmall,
        ),
      );
    }
    if (_previewThumbnail != null && _previewInfo != null) {
      final info = _previewInfo!;
      final rect = _currentRectFor(info);
      final isUncropped = rect.x == 0 &&
          rect.y == 0 &&
          rect.width == info.width &&
          rect.height == info.height;
      final otherCount = widget.library.selected.length - 1;
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            LayoutBuilder(
              builder: (context, constraints) => CropOverlay(
                thumbnail: _previewThumbnail!,
                sourceWidth: info.width!,
                sourceHeight: info.height!,
                rect: rect,
                onChanged: _applyRectFromOverlay,
                maxWidth:
                    constraints.maxWidth.isFinite && constraints.maxWidth < 480
                        ? constraints.maxWidth
                        : 480,
              ),
            ),
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(
                isUncropped
                    ? 'Box covers the full frame -- drag an edge or corner '
                        'to actually crop something.'
                    : 'Crop: ${rect.width}x${rect.height} at '
                        '(${rect.x}, ${rect.y}).',
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ),
            if (otherCount > 0)
              Padding(
                padding: const EdgeInsets.only(top: 2),
                child: Text(
                  'This crop box also applies to $otherCount other selected '
                  'file${otherCount == 1 ? '' : 's'}.',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ),
          ],
        ),
      );
    }
    return const SizedBox.shrink();
  }

  Widget _buildCustomCropFields() {
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        _numberField('X', _cropXController,
            onChanged: (_) => _applyRectFromFields()),
        _numberField('Y', _cropYController,
            onChanged: (_) => _applyRectFromFields()),
        _numberField('Width', _cropWController,
            onChanged: (_) => _applyRectFromFields()),
        _numberField('Height', _cropHController,
            onChanged: (_) => _applyRectFromFields()),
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
    ValueChanged<String>? onChanged,
  }) {
    return SizedBox(
      width: 90,
      child: TextField(
        controller: controller,
        enabled: enabled,
        keyboardType: TextInputType.number,
        decoration: InputDecoration(labelText: label),
        onChanged: onChanged,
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
