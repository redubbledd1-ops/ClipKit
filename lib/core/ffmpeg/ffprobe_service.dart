import 'dart:convert';
import 'dart:io';

import '../models/media_info.dart';
import 'ffmpeg_paths.dart';

class FfprobeException implements Exception {
  final String message;
  FfprobeException(this.message);

  @override
  String toString() => 'FfprobeException: $message';
}

/// Wraps ffprobe to inspect a media file's container/codecs/duration.
class FfprobeService {
  Future<MediaInfo> probe(String filePath) async {
    final result = await Process.run(
      FfmpegPaths.ffprobeExecutable,
      [
        '-v', 'quiet',
        '-print_format', 'json',
        '-show_format',
        '-show_streams',
        filePath,
      ],
    );

    if (result.exitCode != 0) {
      throw FfprobeException(result.stderr.toString().trim());
    }

    final json = jsonDecode(result.stdout as String) as Map<String, dynamic>;
    return MediaInfo.fromProbeJson(json);
  }
}
