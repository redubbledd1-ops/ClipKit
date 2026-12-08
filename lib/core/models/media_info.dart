/// Subset of an ffprobe JSON report (`-print_format json -show_format -show_streams`)
/// that ClipKit needs to decide how to handle a file.
class MediaInfo {
  final Duration duration;
  final String? containerFormat; // ffprobe "format_name", e.g. "matroska,webm"
  final String? videoCodec; // e.g. "vp8", "h264", "hevc"
  final String? audioCodec; // e.g. "opus", "aac", "mp3"
  final int? width;
  final int? height;

  const MediaInfo({
    required this.duration,
    this.containerFormat,
    this.videoCodec,
    this.audioCodec,
    this.width,
    this.height,
  });

  bool get hasVideo => videoCodec != null;
  bool get hasAudio => audioCodec != null;

  factory MediaInfo.fromProbeJson(Map<String, dynamic> json) {
    final format = json['format'] as Map<String, dynamic>? ?? const {};
    final streams = (json['streams'] as List<dynamic>? ?? const [])
        .cast<Map<String, dynamic>>();

    final videoStream = streams.firstWhere(
      (s) => s['codec_type'] == 'video',
      orElse: () => const <String, dynamic>{},
    );
    final audioStream = streams.firstWhere(
      (s) => s['codec_type'] == 'audio',
      orElse: () => const <String, dynamic>{},
    );

    final durationSeconds = double.tryParse(
          format['duration']?.toString() ?? '',
        ) ??
        0.0;

    return MediaInfo(
      duration: Duration(
        milliseconds: (durationSeconds * 1000).round(),
      ),
      containerFormat: format['format_name'] as String?,
      videoCodec: videoStream['codec_name'] as String?,
      audioCodec: audioStream['codec_name'] as String?,
      width: videoStream['width'] as int?,
      height: videoStream['height'] as int?,
    );
  }
}
