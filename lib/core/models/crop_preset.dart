/// Common centered-crop aspect ratios. `custom` means the user typed
/// their own x/y/width/height.
enum CropPreset { none, square, portrait9x16, landscape16x9, custom }

extension CropPresetX on CropPreset {
  String get label => switch (this) {
        CropPreset.none => 'No crop',
        CropPreset.square => 'Square (1:1)',
        CropPreset.portrait9x16 => 'Portrait (9:16)',
        CropPreset.landscape16x9 => 'Landscape (16:9)',
        CropPreset.custom => 'Custom',
      };

  /// Target width/height ratio, or null for `none`/`custom` (custom is
  /// driven by explicit numbers instead).
  double? get aspectRatio => switch (this) {
        CropPreset.square => 1.0,
        CropPreset.portrait9x16 => 9 / 16,
        CropPreset.landscape16x9 => 16 / 9,
        CropPreset.none => null,
        CropPreset.custom => null,
      };
}

/// A crop rectangle in source-pixel coordinates.
class CropRect {
  final int x;
  final int y;
  final int width;
  final int height;

  const CropRect({
    required this.x,
    required this.y,
    required this.width,
    required this.height,
  });

  /// Centered crop that fits [aspectRatio] inside a [sourceWidth] x
  /// [sourceHeight] frame.
  factory CropRect.centeredForAspectRatio({
    required int sourceWidth,
    required int sourceHeight,
    required double aspectRatio,
  }) {
    final sourceRatio = sourceWidth / sourceHeight;
    int width;
    int height;
    if (sourceRatio > aspectRatio) {
      // Source is wider than target: crop the sides.
      height = sourceHeight;
      width = (sourceHeight * aspectRatio).round();
    } else {
      // Source is taller than target: crop top/bottom.
      width = sourceWidth;
      height = (sourceWidth / aspectRatio).round();
    }
    // ffmpeg's crop filter wants even dimensions for yuv420p encoding.
    width -= width % 2;
    height -= height % 2;

    return CropRect(
      x: (sourceWidth - width) ~/ 2,
      y: (sourceHeight - height) ~/ 2,
      width: width,
      height: height,
    );
  }
}
