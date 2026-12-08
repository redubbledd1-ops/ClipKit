import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'ffmpeg_paths.dart';
import 'progress_parser.dart';

/// A running ffmpeg encode: its progress stream and a way to cancel it.
class FfmpegRun {
  final Stream<FfmpegProgress> progress;
  final Future<int> exitCode; // exit code once the process finishes
  final void Function() cancel;

  FfmpegRun({
    required this.progress,
    required this.exitCode,
    required this.cancel,
  });
}

/// Runs ffmpeg.exe with `-progress pipe:1` and exposes progress as a stream.
class FfmpegService {
  Future<FfmpegRun> run(List<String> args) async {
    // Ask ffmpeg to report machine-readable progress on stdout and to
    // never block on a prompt (overwrite confirmations etc.).
    final fullArgs = ['-y', '-progress', 'pipe:1', ...args];

    final process = await Process.start(
      FfmpegPaths.ffmpegExecutable,
      fullArgs,
    );

    final parser = ProgressParser();
    final controller = StreamController<FfmpegProgress>();

    process.stdout
        .transform(utf8.decoder)
        .transform(const LineSplitter())
        .listen((line) {
      final update = parser.addLine(line);
      if (update != null) controller.add(update);
    }, onDone: controller.close);

    // Drain stderr so the process never blocks on a full pipe buffer.
    // ffmpeg writes its human-readable log here; keep it for error reporting.
    final stderrBuffer = StringBuffer();
    process.stderr
        .transform(utf8.decoder)
        .listen(stderrBuffer.write);

    final exitCodeFuture = process.exitCode.then((code) {
      if (code != 0 && stderrBuffer.isNotEmpty) {
        controller.addError(FfmpegRunException(stderrBuffer.toString().trim()));
      }
      return code;
    });

    return FfmpegRun(
      progress: controller.stream,
      exitCode: exitCodeFuture,
      cancel: process.kill,
    );
  }
}

class FfmpegRunException implements Exception {
  final String message;
  FfmpegRunException(this.message);

  @override
  String toString() => 'FfmpegRunException: $message';
}
