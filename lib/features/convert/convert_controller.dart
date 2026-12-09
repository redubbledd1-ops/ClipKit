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
        : _buildVideoArgs(inputPath, outputPath, info, losslessIfPossible, target);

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
    ConvertTarget target,
  ) {
    final compat = _containerCompat(target);
    final videoOk = info.videoCodec != null &&
        compat.videoCodecs.contains(info.videoCodec);
    final audioOk = !info.hasAudio ||
        (info.audioCodec != null &&
            compat.audioCodecs.contains(info.audioCodec));

    if (losslessIfPossible && videoOk && audioOk) {
      return ([
        '-i', inputPath,
        '-c', 'copy',
        outputPath,
      ], null);
    }

    String? note;
    if (losslessIfPossible) {
      note = 'Re-encoding: ${info.videoCodec ?? "codec"} isn\'t compatible '
          'with ${target.label}, so falling back to ${compat.fallbackLabel}.';
    }

    return ([
      '-i', inputPath,
      ...compat.fallbackArgs,
      outputPath,
    ], note);
  }

  /// Which codecs can be copied straight into each container without
  /// re-encoding, and what to re-encode to when they can't be.
  _ContainerCompat _containerCompat(ConvertTarget target) => switch (target) {
        ConvertTarget.mp4 ||
        ConvertTarget.mov =>
          _ContainerCompat(
            videoCodecs: mp4CopyableVideoCodecs,
            audioCodecs: mp4CopyableAudioCodecs,
            fallbackArgs: const [
              '-c:v', 'libx264',
              '-crf', '18',
              '-pix_fmt', 'yuv420p',
              '-c:a', 'aac',
              '-b:a', '192k',
            ],
            fallbackLabel: 'H.264/AAC',
          ),
        ConvertTarget.mkv => _ContainerCompat(
            // MKV is a flexible container that also happily holds the
            // common open codecs, on top of everything MP4 can.
            videoCodecs: {...mp4CopyableVideoCodecs, 'vp8', 'vp9'},
            audioCodecs: {...mp4CopyableAudioCodecs, 'opus', 'vorbis', 'flac'},
            fallbackArgs: const [
              '-c:v', 'libx264',
              '-crf', '18',
              '-pix_fmt', 'yuv420p',
              '-c:a', 'aac',
              '-b:a', '192k',
            ],
            fallbackLabel: 'H.264/AAC',
          ),
        ConvertTarget.webm => _ContainerCompat(
            videoCodecs: const {'vp8', 'vp9', 'av1'},
            audioCodecs: const {'opus', 'vorbis'},
            fallbackArgs: const [
              '-c:v', 'libvpx-vp9',
              '-crf', '32',
              '-b:v', '0',
              // libvpx-vp9's default speed is impractically slow for a
              // desktop batch tool (easily 10x+ longer than the clip
              // itself); realtime deadline trades some quality for an
              // encode that finishes in a reasonable time.
              '-deadline', 'realtime',
              '-cpu-used', '5',
              '-row-mt', '1',
              '-c:a', 'libopus',
              '-b:a', '128k',
            ],
            fallbackLabel: 'VP9/Opus',
          ),
        ConvertTarget.avi => _ContainerCompat(
            videoCodecs: const {'mpeg4', 'msmpeg4v3', 'mjpeg'},
            audioCodecs: const {'mp3', 'ac3', 'pcm_s16le'},
            fallbackArgs: const [
              '-c:v', 'mpeg4',
              '-q:v', '4',
              '-c:a', 'libmp3lame',
              '-b:a', '192k',
            ],
            fallbackLabel: 'MPEG-4/MP3',
          ),
        _ => throw StateError('${target.name} is not a video target'),
      };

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
      _ => throw StateError('${target.name} is not audio-only'),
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

class _ContainerCompat {
  final Set<String> videoCodecs;
  final Set<String> audioCodecs;
  final List<String> fallbackArgs;
  final String fallbackLabel;

  const _ContainerCompat({
    required this.videoCodecs,
    required this.audioCodecs,
    required this.fallbackArgs,
    required this.fallbackLabel,
  });
}
