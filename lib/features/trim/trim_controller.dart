import 'package:path/path.dart' as p;

import '../../core/ffmpeg/ffprobe_service.dart';
import '../../core/io/default_output_dir.dart';
import '../../core/models/job.dart';

/// Builds Trim jobs: cuts out [start, end) with a stream copy (no
/// re-encode, so it's fast), keeping the file's own container/codec.
///
/// [end] is given as an offset *from the end of this particular file*,
/// not an absolute timestamp: when several selected files have
/// different lengths, "keep up to the last 10s" should mean the same
/// thing for a 1-minute clip and a 20-minute one, so the screen works
/// out how much is being trimmed off the back of the file it previewed
/// and every other file re-derives its own absolute end from that same
/// offset and its own duration.
class TrimController {
  final FfprobeService _ffprobeService;

  TrimController({FfprobeService? ffprobeService})
      : _ffprobeService = ffprobeService ?? FfprobeService();

  Future<Job> buildJob({
    required String inputPath,
    required Duration start,
    required Duration endOffsetFromEnd,
    String? outputDir,
  }) async {
    final info = await _ffprobeService.probe(inputPath);
    final end = info.duration - endOffsetFromEnd;

    if (end <= start) {
      throw Exception(
        'End time goes past the start for this '
        '${_formatDuration(info.duration)} clip (would end at '
        '${_formatDuration(end)}).',
      );
    }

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

  String _formatDuration(Duration d) {
    final clamped = d.isNegative ? Duration.zero : d;
    final seconds = clamped.inSeconds.remainder(60).toString().padLeft(2, '0');
    return '${clamped.inMinutes}:$seconds';
  }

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
