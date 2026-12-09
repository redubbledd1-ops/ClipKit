import 'package:path/path.dart' as p;

import '../../core/ffmpeg/ffprobe_service.dart';
import '../../core/ffmpeg/mp4_compat.dart';
import '../../core/io/default_output_dir.dart';
import '../../core/models/convert_target.dart';
import '../../core/models/job.dart';
import '../../core/models/media_info.dart';

/// Builds ffmpeg [Job]s for the Convert tool: probes each input file,
/// decides remux-vs-reencode for lossless MP4 conversion, and picks a
/// safe output path that never overwrites the source.
class ConvertController {
  final FfprobeService _ffprobeService;

  ConvertController({FfprobeService? ffprobeService})
      : _ffprobeService = ffprobeService ?? FfprobeService();

  Future<Job> buildJob({
    required String inputPath,
    required ConvertTarget target,
    required bool losslessIfPossible,
    String? outputDir,
  }) async {
    final info = await _ffprobeService.probe(inputPath);
    final outputPath = _resolveOutputPath(inputPath, outputDir, target);

    final (args, note) = target.isAudioOnly
        ? _buildAudioArgs(inputPath, outputPath, target)
        : _buildVideoArgs(inputPath, outputPath, info, losslessIfPossible);

    return Job(
      id: '${DateTime.now().microsecondsSinceEpoch}_${p.basename(inputPath)}',
      inputPath: inputPath,
      outputPath: outputPath,
      ffmpegArgs: args,
      totalDuration: info.duration,
      note: note,
    );
  }

  /// Used when "convert to a different format" is off: keeps the file's
  /// own container/codec (a straight stream copy), just like adding it to
  /// Compress or Crop without touching the format.
  Future<Job> buildPassthroughJob({
    required String inputPath,
    String? outputDir,
  }) async {
    final info = await _ffprobeService.probe(inputPath);
    final ext = p.extension(inputPath);
    final dir = resolveOutputDir(inputPath, outputDir);
    final baseName = p.basenameWithoutExtension(inputPath);
    var outputPath = p.join(dir, '$baseName$ext');
    if (p.equals(outputPath, inputPath)) {
      outputPath = p.join(dir, '${baseName}_clipkit$ext');
    }

    return Job(
      id: '${DateTime.now().microsecondsSinceEpoch}_${p.basename(inputPath)}',
      inputPath: inputPath,
      outputPath: outputPath,
      ffmpegArgs: ['-i', inputPath, '-c', 'copy', outputPath],
      totalDuration: info.duration,
      note: null,
    );
  }

  (List<String>, String?) _buildVideoArgs(
    String inputPath,
    String outputPath,
    MediaInfo info,
    bool losslessIfPossible,
  ) {
    final videoOk = info.videoCodec != null &&
        mp4CopyableVideoCodecs.contains(info.videoCodec);
    final audioOk = !info.hasAudio ||
        (info.audioCodec != null &&
            mp4CopyableAudioCodecs.contains(info.audioCodec));

    if (losslessIfPossible && videoOk && audioOk) {
      return ([
        '-i', inputPath,
        '-c', 'copy',
        outputPath,
      ], null);
    }

    String? note;
    if (losslessIfPossible) {
      note = 'Re-encoding: ${info.videoCodec ?? "codec"} can\'t be remuxed '
          'into MP4, so falling back to H.264/AAC.';
    }

    return ([
      '-i', inputPath,
      '-c:v', 'libx264',
      '-crf', '18',
      '-pix_fmt', 'yuv420p',
      '-c:a', 'aac',
      '-b:a', '192k',
      outputPath,
    ], note);
  }

  (List<String>, String?) _buildAudioArgs(
    String inputPath,
    String outputPath,
    ConvertTarget target,
  ) {
    final codecArgs = switch (target) {
      ConvertTarget.mp3 => ['-c:a', 'libmp3lame', '-b:a', '192k'],
      ConvertTarget.aac => ['-c:a', 'aac', '-b:a', '192k'],
      ConvertTarget.wav => ['-c:a', 'pcm_s16le'],
      ConvertTarget.flac => ['-c:a', 'flac'],
      ConvertTarget.mp4 => throw StateError('mp4 is not audio-only'),
    };

    return ([
      '-i', inputPath,
      '-vn',
      ...codecArgs,
      outputPath,
    ], null);
  }

  /// Writes into [outputDir] if given, otherwise next to the source file.
  /// Always avoids colliding with the source path.
  String _resolveOutputPath(
    String inputPath,
    String? outputDir,
    ConvertTarget target,
  ) {
    final dir = resolveOutputDir(inputPath, outputDir);
    final baseName = p.basenameWithoutExtension(inputPath);
    var outputPath = p.join(dir, '$baseName.${target.extension}');

    if (p.equals(outputPath, inputPath)) {
      outputPath = p.join(dir, '${baseName}_clipkit.${target.extension}');
    }
    return outputPath;
  }
}
