/// One `-progress pipe:1` update block from ffmpeg.
class FfmpegProgress {
  final Duration outTime;
  final double? speed; // e.g. 1.02 for "1.02x"
  final bool done;

  const FfmpegProgress({required this.outTime, this.speed, this.done = false});
}

/// Parses ffmpeg's `-progress pipe:1` key=value stream.
///
/// ffmpeg writes one `key=value` line at a time and closes each update
/// block with a line `progress=continue` (or `progress=end` when finished).
/// Feed it raw stdout lines; it emits one [FfmpegProgress] per block.
class ProgressParser {
  final Map<String, String> _current = {};

  FfmpegProgress? addLine(String line) {
    final eq = line.indexOf('=');
    if (eq == -1) return null;
    final key = line.substring(0, eq).trim();
    final value = line.substring(eq + 1).trim();

    if (key == 'progress') {
      final result = _buildProgress(done: value == 'end');
      _current.clear();
      return result;
    }

    _current[key] = value;
    return null;
  }

  FfmpegProgress _buildProgress({required bool done}) {
    final outTimeMs = double.tryParse(_current['out_time_ms'] ?? '');
    final outTime = outTimeMs != null
        ? Duration(microseconds: outTimeMs.round())
        : Duration.zero;

    final speedRaw = _current['speed']; // e.g. "1.02x" or "N/A"
    final speed = speedRaw != null
        ? double.tryParse(speedRaw.replaceAll('x', '').trim())
        : null;

    return FfmpegProgress(outTime: outTime, speed: speed, done: done);
  }
}
