import 'dart:io';

import 'package:path/path.dart' as p;

/// Resolves where ffmpeg.exe / ffprobe.exe live.
///
/// Dev: override via [ffmpegPathOverride] / [ffprobePathOverride], e.g. point
/// at a local install while the shipped binaries aren't in the repo.
/// Release: binaries are bundled next to clipkit.exe.
class FfmpegPaths {
  static String? ffmpegPathOverride;
  static String? ffprobePathOverride;

  static String get ffmpegExecutable =>
      ffmpegPathOverride ?? _nextToExe('ffmpeg.exe');

  static String get ffprobeExecutable =>
      ffprobePathOverride ?? _nextToExe('ffprobe.exe');

  static String _nextToExe(String fileName) {
    final exeDir = p.dirname(Platform.resolvedExecutable);
    return p.join(exeDir, fileName);
  }
}
