import 'package:path/path.dart' as p;

import '../../core/ffmpeg/ffprobe_service.dart';
import '../../core/io/default_output_dir.dart';
import '../../core/models/job.dart';

/// Builds Trim jobs: cuts out [start, end) with a stream copy (no
/// re-encode, so it's fast), keeping the file's own container/codec.
class TrimController {
  final FfprobeService _ffprobeService;

  TrimController({FfprobeService? ffprobeService})
      : _ffprobeService = ffprobeService ?? FfprobeService();

  Future<Job> buildJob({
    required String inputPath,
    required Duration start,
    required Duration end,
    String? outputDir,
  }) async {
    if (end <= start) {
      throw Exception('End time must be after the start time.');
    }

    final info = await _ffprobeService.probe(inputPath);
    final duration = end - start;
    final outputPath = _resolveOutputPath(inputPath, outputDir);

    final args = [
      // -ss/-t as input options: fast (keyframe-seek) and both are
      // relative to the original input, avoiding the -to-after--i
      // "is it absolute or post-seek" ambiguity.
      '-ss', _seconds(start),
      '-t', _seconds(duration),
      '-i', inputPath,
      '-c', 'copy',
      '-avoid_negative_ts', 'make_zero',
      outputPath,
    ];

    return Job(
      id: '${DateTime.now().microsecondsSinceEpoch}_${p.basename(inputPath)}',
      inputPath: inputPath,
      outputPath: outputPath,
      ffmpegArgs: args,
      totalDuration: duration.compareTo(info.duration) < 0
          ? duration
          : info.duration,
    );
  }

  String _seconds(Duration d) => (d.inMilliseconds / 1000).toStringAsFixed(3);

  String _resolveOutputPath(String inputPath, String? outputDir) {
    final dir = resolveOutputDir(inputPath, outputDir);
    final ext = p.extension(inputPath);
    final baseName = p.basenameWithoutExtension(inputPath);
    var outputPath = p.join(dir, '${baseName}_trim$ext');
    if (p.equals(outputPath, inputPath)) {
      outputPath = p.join(dir, '${baseName}_trim_clipkit$ext');
    }
    return outputPath;
  }
}
