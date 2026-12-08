/// Quality presets for Compress (CRF-based, libx264). Lower CRF = better
/// quality and a bigger file; higher CRF = smaller file, more loss.
enum CompressPreset { small, medium, highQuality }

extension CompressPresetX on CompressPreset {
  int get crf => switch (this) {
        CompressPreset.small => 28,
        CompressPreset.medium => 23,
        CompressPreset.highQuality => 18,
      };

  String get label => switch (this) {
        CompressPreset.small => 'Small file',
        CompressPreset.medium => 'Medium quality',
        CompressPreset.highQuality => 'High quality',
      };
}
