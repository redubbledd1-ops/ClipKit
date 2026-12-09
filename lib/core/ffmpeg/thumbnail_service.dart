import 'dart:io';

import 'package:path/path.dart' as p;

import 'ffmpeg_paths.dart';

class ThumbnailException implements Exception {
  final String message;
  ThumbnailException(this.message);

  @override
  String toString() => message;
}

/// Grabs a single representative frame from a video file, for the visual
/// crop preview. Cached on disk per input path so re-selecting the same
/// file doesn't re-run ffmpeg.
class ThumbnailService {
  Future<File> extractFrame(String inputPath, {Duration? duration}) async {
    final tempDir = Directory.systemTemp;
    final hash = (inputPath.hashCode & 0x7fffffff).toRadixString(16);
    final outPath = p.join(tempDir.path, 'clipkit_thumb_$hash.jpg');
    final existing = File(outPath);
    if (await existing.exists()) return existing;

    // A frame ~10% into the clip tends to avoid black intro frames,
    // capped so very short clips still get a valid timestamp.
    final seekSeconds = duration == null
        ? 0.5
        : (duration.inMilliseconds / 1000 * 0.1).clamp(0.0, 5.0);

    final result = await Process.run(FfmpegPaths.ffmpegExecutable, [
      '-y',
      '-ss', seekSeconds.toStringAsFixed(3),
      '-i', inputPath,
      '-frames:v', '1',
      '-vf', 'scale=640:-2',
      outPath,
    ]);

    if (result.exitCode != 0 || !await existing.exists()) {
      throw ThumbnailException(result.stderr.toString().trim());
    }
    return existing;
  }
}
