import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;

/// Resolves where ffmpeg.exe / ffprobe.exe live.
///
/// Release: binaries are bundled next to clipkit.exe.
/// Dev: if they're not next to the exe (true for `flutter run`, which
/// puts the binary deep in build/), fall back to any `ffmpeg-*/bin/`
/// folder extracted next to the project (e.g. a gyan.dev full build
/// zip) so a developer doesn't have to copy exes into the build output
/// after every rebuild. Override explicitly via [ffmpegPathOverride] /
/// [ffprobePathOverride] to point somewhere else entirely.
class FfmpegPaths {
  static String? ffmpegPathOverride;
  static String? ffprobePathOverride;

  static String get ffmpegExecutable =>
      ffmpegPathOverride ?? _resolve('ffmpeg.exe');

  static String get ffprobeExecutable =>
      ffprobePathOverride ?? _resolve('ffprobe.exe');

  static String _resolve(String fileName) {
    final nextToExe = p.join(p.dirname(Platform.resolvedExecutable), fileName);
    if (File(nextToExe).existsSync()) return nextToExe;

    final devBuild = _findDevBuild(fileName);
    if (devBuild != null) return devBuild;

    return nextToExe;
  }

  static String? _findDevBuild(String fileName) {
    if (!kDebugMode) return null;
    try {
      for (final entry in Directory.current.listSync()) {
        if (entry is Directory && p.basename(entry.path).startsWith('ffmpeg-')) {
          final candidate = p.join(entry.path, 'bin', fileName);
          if (File(candidate).existsSync()) return candidate;
        }
      }
    } catch (_) {
      // Directory.current may not be the project root (e.g. running the
      // built exe directly) -- next-to-exe is already the fallback.
    }
    return null;
  }
}
