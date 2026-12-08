/// Output formats the Convert tool can produce.
enum ConvertTarget { mp4, mp3, aac, wav, flac }

extension ConvertTargetX on ConvertTarget {
  bool get isAudioOnly => this != ConvertTarget.mp4;

  String get extension => switch (this) {
        ConvertTarget.mp4 => 'mp4',
        ConvertTarget.mp3 => 'mp3',
        ConvertTarget.aac => 'aac',
        ConvertTarget.wav => 'wav',
        ConvertTarget.flac => 'flac',
      };

  String get label => switch (this) {
        ConvertTarget.mp4 => 'MP4 (video)',
        ConvertTarget.mp3 => 'MP3 (audio)',
        ConvertTarget.aac => 'AAC (audio)',
        ConvertTarget.wav => 'WAV (audio)',
        ConvertTarget.flac => 'FLAC (audio)',
      };
}
