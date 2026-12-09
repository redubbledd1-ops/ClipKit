import 'package:path/path.dart' as p;

import '../../core/ffmpeg/ffprobe_service.dart';
import '../../core/ffmpeg/mp4_compat.dart';
import '../../core/io/default_output_dir.dart';
import '../../core/models/crop_preset.dart';
import '../../core/models/job.dart';

/// Builds Crop/Resize jobs: probes each file to know its resolution (for
/// centered crop presets) and whether its audio can be copied untouched
/// into MP4, then applies crop and/or scale filters.
class CropResizeController {
  final FfprobeService _ffprobeService;

  CropResizeController({FfprobeService? ffprobeService})
      : _ffprobeService = ffprobeService ?? FfprobeService();

  Future<Job> buildJob({
    required String inputPath,
    required CropPreset cropPreset,
    CropRect? customCrop,
    int? resizeWidth,
    int? resizeHeight,
    String? outputDir,
  }) async {
    final info = await _ffprobeService.probe(inputPath);
    final outputPath = _resolveOutputPath(inputPath, outputDir);

    final crop = _resolveCrop(cropPreset, customCrop, info.width, info.height);
    final filters = <String>[];
    if (crop != null) {
      filters.add('crop=${crop.width}:${crop.height}:${crop.x}:${crop.y}');
    }
    if (resizeWidth != null && resizeHeight != null) {
      filters.add('scale=$resizeWidth:$resizeHeight');
    }

    final audioCopyOk = !info.hasAudio ||
        (info.audioCodec != null &&
            mp4CopyableAudioCodecs.contains(info.audioCodec));

    final args = [
      '-i', inputPath,
      if (filters.isNotEmpty) ...['-vf', filters.join(',')],
      '-c:v', 'libx264',
      '-crf', '18',
      '-pix_fmt', 'yuv420p',
      if (audioCopyOk) ...['-c:a', 'copy'] else ...['-c:a', 'aac', '-b:a', '192k'],
      outputPath,
    ];

    return Job(
      id: '${DateTime.now().microsecondsSinceEpoch}_${p.basename(inputPath)}',
      inputPath: inputPath,
      outputPath: outputPath,
      ffmpegArgs: args,
      totalDuration: info.duration,
    );
  }

  CropRect? _resolveCrop(
    CropPreset preset,
    CropRect? customCrop,
    int? sourceWidth,
    int? sourceHeight,
  ) {
    if (preset == CropPreset.none) return null;
    if (preset == CropPreset.custom) return customCrop;

    final aspectRatio = preset.aspectRatio;
    if (aspectRatio == null || sourceWidth == null || sourceHeight == null) {
      return null;
    }
    return CropRect.centeredForAspectRatio(
      sourceWidth: sourceWidth,
      sourceHeight: sourceHeight,
      aspectRatio: aspectRatio,
    );
  }

  String _resolveOutputPath(String inputPath, String? outputDir) {
    final dir = resolveOutputDir(inputPath, outputDir);
    final baseName = p.basenameWithoutExtension(inputPath);
    var outputPath = p.join(dir, '$baseName.mp4');

    if (p.equals(outputPath, inputPath)) {
      outputPath = p.join(dir, '${baseName}_clipkit.mp4');
    }
    return outputPath;
  }
}
