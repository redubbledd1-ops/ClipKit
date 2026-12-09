import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../../core/ffmpeg/ffprobe_service.dart';
import '../../core/io/default_output_dir.dart';
import '../../core/models/job.dart';
import '../../core/models/media_info.dart';

class _Resolution {
  final int width;
  final int height;
  const _Resolution(this.width, this.height);
}

/// Thrown when the selected files can't be merged together (e.g. mixing
/// audio-only files like mp3 with video clips). Its message is shown
/// as-is in the merge error banner.
class MergeIncompatibleFilesException implements Exception {
  final String message;
  MergeIncompatibleFilesException(this.message);

  @override
  String toString() => message;
}

/// Builds a single Merge job out of an ordered list of input files.
///
/// When every input shares the same video/audio codec and resolution,
/// merging is lossless: the concat demuxer just copies the streams
/// (`-f concat -c copy`). Otherwise inputs are scaled/padded to a common
/// resolution and re-encoded via the concat filter.
class MergeController {
  final FfprobeService _ffprobeService;

  MergeController({FfprobeService? ffprobeService})
      : _ffprobeService = ffprobeService ?? FfprobeService();

  Future<Job> buildJob({
    required List<String> inputPaths,
    required String outputFileName,
    String? outputDir,
  }) async {
    assert(inputPaths.length >= 2, 'Need at least two files to merge');

    final infos = <MediaInfo>[];
    for (final path in inputPaths) {
      infos.add(await _ffprobeService.probe(path));
    }

    final hasVideo = infos.any((i) => i.hasVideo);
    final hasAudioOnly = infos.any((i) => !i.hasVideo);
    if (hasVideo && hasAudioOnly) {
      throw MergeIncompatibleFilesException(
        "Can't mix audio-only files (like mp3) with video clips in Merge. "
        'Merge mp3s together with other mp3s, or video files together '
        'with other video files.',
      );
    }
    final audioOnly = !hasVideo;
    final losslessCopy =
        audioOnly ? _canUseAudioConcatDemuxer(infos) : _canUseConcatDemuxer(infos);

    final outputPath = _resolveOutputPath(
      inputPaths,
      outputDir,
      outputFileName,
      audioOnly: audioOnly,
      audioCodec: losslessCopy ? infos.first.audioCodec : null,
    );
    final totalDuration = infos.fold<Duration>(
      Duration.zero,
      (sum, info) => sum + info.duration,
    );

    final List<String> args;
    String? note;

    if (audioOnly) {
      if (losslessCopy) {
        final listFile = await _writeConcatList(inputPaths);
        args = [
          '-f', 'concat',
          '-safe', '0',
          '-i', listFile.path,
          '-c', 'copy',
          outputPath,
        ];
      } else {
        note = 'Re-encoding: these audio files use different codecs, so '
            'merging needs to transcode them to match first.';
        args = [
          ..._buildAudioConcatFilterArgs(inputPaths),
          outputPath,
        ];
      }
    } else if (losslessCopy) {
      final listFile = await _writeConcatList(inputPaths);
      args = [
        '-f', 'concat',
        '-safe', '0',
        '-i', listFile.path,
        '-c', 'copy',
        outputPath,
      ];
    } else {
      note = 'Re-encoding: clips have different codecs or resolutions, so '
          'merging needs to scale/pad them to match first.';
      final target = _commonResolution(infos);
      args = [
        ..._buildConcatFilterArgs(inputPaths, infos, target),
        outputPath,
      ];
    }

    return Job(
      id: '${DateTime.now().microsecondsSinceEpoch}_merge',
      inputPath: inputPaths.first,
      outputPath: outputPath,
      ffmpegArgs: args,
      totalDuration: totalDuration,
      note: note,
    );
  }

  bool _canUseConcatDemuxer(List<MediaInfo> infos) {
    final first = infos.first;
    return infos.every((i) =>
        i.videoCodec == first.videoCodec &&
        i.audioCodec == first.audioCodec &&
        i.width == first.width &&
        i.height == first.height);
  }

  bool _canUseAudioConcatDemuxer(List<MediaInfo> infos) {
    final first = infos.first;
    return infos.every((i) => i.audioCodec == first.audioCodec);
  }

  _Resolution _commonResolution(List<MediaInfo> infos) {
    var width = 0;
    var height = 0;
    for (final info in infos) {
      final w = info.width ?? 0;
      final h = info.height ?? 0;
      if (w * h > width * height) {
        width = w;
        height = h;
      }
    }
    // -2 keeps dimensions even, required for yuv420p.
    width -= width % 2;
    height -= height % 2;
    return _Resolution(width, height);
  }

  /// Scales/pads every clip to [target] and concatenates. A clip without
  /// its own audio track (e.g. a silent screen recording) gets a matching
  /// length of silence synthesized, so mixed "setups" just work.
  List<String> _buildConcatFilterArgs(
    List<String> inputPaths,
    List<MediaInfo> infos,
    _Resolution target,
  ) {
    final args = <String>[];
    for (final path in inputPaths) {
      args.addAll(['-i', path]);
    }

    final n = inputPaths.length;
    var nextInputIndex = n;
    final audioLabels = <String>[];
    for (var i = 0; i < n; i++) {
      if (infos[i].hasAudio) {
        audioLabels.add('[$i:a]');
      } else {
        final silentIndex = nextInputIndex++;
        final seconds = infos[i].duration.inMilliseconds / 1000;
        args.addAll([
          '-f', 'lavfi',
          '-t', seconds.toStringAsFixed(3),
          '-i', 'anullsrc=channel_layout=stereo:sample_rate=48000',
        ]);
        audioLabels.add('[$silentIndex:a]');
      }
    }

    final filterParts = <String>[];
    for (var i = 0; i < n; i++) {
      filterParts.add(
        '[$i:v]scale=${target.width}:${target.height}:'
        'force_original_aspect_ratio=decrease,'
        'pad=${target.width}:${target.height}:(ow-iw)/2:(oh-ih)/2,'
        'setsar=1[v$i]',
      );
    }
    final concatInputs = StringBuffer();
    for (var i = 0; i < n; i++) {
      concatInputs.write('[v$i]${audioLabels[i]}');
    }
    filterParts.add('${concatInputs}concat=n=$n:v=1:a=1[outv][outa]');

    args.addAll([
      '-filter_complex', filterParts.join(';'),
      '-map', '[outv]',
      '-map', '[outa]',
      '-c:v', 'libx264',
      '-crf', '18',
      '-pix_fmt', 'yuv420p',
      '-c:a', 'aac',
      '-b:a', '192k',
    ]);
    return args;
  }

  /// Audio-only merge (e.g. several mp3s with different codecs):
  /// concatenate and re-encode to AAC, no video involved.
  List<String> _buildAudioConcatFilterArgs(List<String> inputPaths) {
    final args = <String>[];
    for (final path in inputPaths) {
      args.addAll(['-i', path]);
    }

    final n = inputPaths.length;
    final concatInputs = StringBuffer();
    for (var i = 0; i < n; i++) {
      concatInputs.write('[$i:a]');
    }
    final filter = '${concatInputs}concat=n=$n:v=0:a=1[outa]';

    args.addAll([
      '-filter_complex', filter,
      '-map', '[outa]',
      '-c:a', 'aac',
      '-b:a', '192k',
    ]);
    return args;
  }

  /// Writes an ffmpeg concat-demuxer list file (`file '...'` per line) to
  /// a temp dir; ffmpeg reads it via `-f concat -i <listFile>`.
  Future<File> _writeConcatList(List<String> inputPaths) async {
    final tempDir = await getTemporaryDirectory();
    final listFile = File(p.join(
      tempDir.path,
      'clipkit_merge_${DateTime.now().microsecondsSinceEpoch}.txt',
    ));
    final lines = inputPaths.map((path) {
      final escaped = path.replaceAll("'", r"'\''");
      return "file '$escaped'";
    }).join('\n');
    await listFile.writeAsString(lines);
    return listFile;
  }

  String _resolveOutputPath(
    List<String> inputPaths,
    String? outputDir,
    String outputFileName, {
    required bool audioOnly,
    String? audioCodec,
  }) {
    final dir = resolveOutputDir(inputPaths.first, outputDir);
    final baseName = outputFileName.trim().isEmpty
        ? 'merged'
        : p.basenameWithoutExtension(outputFileName.trim());
    final ext = audioOnly ? _audioOutputExtension(audioCodec) : 'mp4';
    var outputPath = p.join(dir, '$baseName.$ext');

    if (inputPaths.any((input) => p.equals(input, outputPath))) {
      outputPath = p.join(dir, '${baseName}_clipkit.$ext');
    }
    return outputPath;
  }

  String _audioOutputExtension(String? audioCodec) {
    return switch (audioCodec) {
      'mp3' => 'mp3',
      'aac' => 'm4a',
      'flac' => 'flac',
      'vorbis' => 'ogg',
      'opus' => 'opus',
      _ => 'm4a',
    };
  }
}
