/// Optional output height cap for Compress. `null` means keep the
/// source resolution.
enum DownscaleOption { original, p1080, p720, p480 }

extension DownscaleOptionX on DownscaleOption {
  int? get targetHeight => switch (this) {
        DownscaleOption.original => null,
        DownscaleOption.p1080 => 1080,
        DownscaleOption.p720 => 720,
        DownscaleOption.p480 => 480,
      };

  String get label => switch (this) {
        DownscaleOption.original => 'Original resolution',
        DownscaleOption.p1080 => '1080p',
        DownscaleOption.p720 => '720p',
        DownscaleOption.p480 => '480p',
      };
}
