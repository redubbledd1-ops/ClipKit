import 'package:path/path.dart' as p;

import '../../core/ffmpeg/ffprobe_service.dart';
import '../../core/io/default_output_dir.dart';
import '../../core/models/compress_preset.dart';
import '../../core/models/downscale_option.dart';
import '../../core/models/job.dart';

const _audioBitrateKbps = 128;
// Below this, libx264 output looks visibly broken; warn instead of
// silently shipping an unwatchable file.
const _minSensibleVideoBitrateKbps = 150;

class CompressController {
  final FfprobeService _ffprobeService;

  CompressController({FfprobeService? ffprobeService})
      : _ffprobeService = ffprobeService ?? FfprobeService();

  /// Builds a Compress job. Either [preset] (CRF) or [targetSizeMb] drives
  /// quality — pass exactly one; the other should be null.
  Future<Job> buildJob({
    required String inputPath,
    CompressPreset? preset,
    double? targetSizeMb,
    required DownscaleOption downscale,
    String? outputDir,
  }) async {
    assert(
      (preset == null) != (targetSizeMb == null),
      'Pass exactly one of preset or targetSizeMb',
    );

    final info = await _ffprobeService.probe(inputPath);
    final outputPath = _resolveOutputPath(inputPath, outputDir);

    final scaleArgs = _buildScaleArgs(downscale);

    final (qualityArgs, note) = targetSizeMb != null
        ? _buildTargetSizeArgs(targetSizeMb, info.duration)
        : _buildPresetArgs(preset!);

    final args = [
      '-i', inputPath,
      ...scaleArgs,
      '-c:v', 'libx264',
      ...qualityArgs,
      '-pix_fmt', 'yuv420p',
      '-c:a', 'aac',
      '-b:a', '${_audioBitrateKbps}k',
      outputPath,
    ];

    return Job(
      id: '${DateTime.now().microsecondsSinceEpoch}_${p.basename(inputPath)}',
      inputPath: inputPath,
      outputPath: outputPath,
      ffmpegArgs: args,
      totalDuration: info.duration,
      note: note,
    );
  }

  List<String> _buildScaleArgs(DownscaleOption downscale) {
    final height = downscale.targetHeight;
    if (height == null) return const [];
    // -2 keeps width even and preserves aspect ratio.
    return ['-vf', 'scale=-2:$height'];
  }

  (List<String>, String?) _buildPresetArgs(CompressPreset preset) {
    return (['-crf', '${preset.crf}', '-preset', 'medium'], null);
  }

  (List<String>, String?) _buildTargetSizeArgs(
    double targetSizeMb,
    Duration duration,
  ) {
    final durationSeconds = duration.inMilliseconds / 1000.0;
    final targetKilobits = targetSizeMb * 8192; // MB -> kilobits
    final totalBitrateKbps = targetKilobits / durationSeconds;
    var videoBitrateKbps = (totalBitrateKbps - _audioBitrateKbps).round();

    String? note;
    if (videoBitrateKbps < _minSensibleVideoBitrateKbps) {
      note = 'Target size is very tight for this length; quality will '
          'suffer. Using a minimum video bitrate of '
          '${_minSensibleVideoBitrateKbps}kbps instead.';
      videoBitrateKbps = _minSensibleVideoBitrateKbps;
    }

    return ([
      '-b:v', '${videoBitrateKbps}k',
      '-maxrate', '${videoBitrateKbps}k',
      '-bufsize', '${videoBitrateKbps * 2}k',
      '-preset', 'medium',
    ], note);
  }

  String _resolveOutputPath(String inputPath, String? outputDir) {
    final dir = resolveOutputDir(inputPath, outputDir);
    final baseName = p.basenameWithoutExtension(inputPath);
    var outputPath = p.join(dir, '$baseName.mp4');

    if (p.equals(outputPath, inputPath)) {
      outputPath = p.join(dir, '${baseName}_compressed.mp4');
    }
    return outputPath;
  }
}
