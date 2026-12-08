import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../../core/ffmpeg/ffprobe_service.dart';
import '../../core/models/job.dart';
import '../../core/models/media_info.dart';

class _Resolution {
  final int width;
  final int height;
  const _Resolution(this.width, this.height);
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

    final outputPath =
        _resolveOutputPath(inputPaths, outputDir, outputFileName);
    final totalDuration = infos.fold<Duration>(
      Duration.zero,
      (sum, info) => sum + info.duration,
    );

    final List<String> args;
    String? note;

    if (_canUseConcatDemuxer(infos)) {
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
        ..._buildConcatFilterArgs(inputPaths, target),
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

  List<String> _buildConcatFilterArgs(
    List<String> inputPaths,
    _Resolution target,
  ) {
    final args = <String>[];
    for (final path in inputPaths) {
      args.addAll(['-i', path]);
    }

    final n = inputPaths.length;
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
      concatInputs.write('[v$i][$i:a]');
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
    String outputFileName,
  ) {
    final dir = outputDir ?? p.dirname(inputPaths.first);
    final baseName = outputFileName.trim().isEmpty
        ? 'merged'
        : p.basenameWithoutExtension(outputFileName.trim());
    var outputPath = p.join(dir, '$baseName.mp4');

    if (inputPaths.any((input) => p.equals(input, outputPath))) {
      outputPath = p.join(dir, '${baseName}_clipkit.mp4');
    }
    return outputPath;
  }
}
