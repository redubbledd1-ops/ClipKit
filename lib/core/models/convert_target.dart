/// Output formats the Convert tool can produce.
enum ConvertTarget { mp4, mkv, mov, webm, avi, mp3, aac, wav, flac }

extension ConvertTargetX on ConvertTarget {
  bool get isAudioOnly => switch (this) {
        ConvertTarget.mp3 ||
        ConvertTarget.aac ||
        ConvertTarget.wav ||
        ConvertTarget.flac =>
          true,
        _ => false,
      };

  String get extension => switch (this) {
        ConvertTarget.mp4 => 'mp4',
        ConvertTarget.mkv => 'mkv',
        ConvertTarget.mov => 'mov',
        ConvertTarget.webm => 'webm',
        ConvertTarget.avi => 'avi',
        ConvertTarget.mp3 => 'mp3',
        ConvertTarget.aac => 'aac',
        ConvertTarget.wav => 'wav',
        ConvertTarget.flac => 'flac',
      };

  String get label => switch (this) {
        ConvertTarget.mp4 => 'MP4 (video)',
        ConvertTarget.mkv => 'MKV (video)',
        ConvertTarget.mov => 'MOV (video)',
        ConvertTarget.webm => 'WebM (video)',
        ConvertTarget.avi => 'AVI (video)',
        ConvertTarget.mp3 => 'MP3 (audio)',
        ConvertTarget.aac => 'AAC (audio)',
        ConvertTarget.wav => 'WAV (audio)',
        ConvertTarget.flac => 'FLAC (audio)',
      };
}
