/// A file that couldn't be added to a tool's queue (e.g. ffprobe failed
/// on it), kept around so the reason stays visible instead of vanishing
/// in a snackbar.
class SkippedFile {
  final String path;
  final String reason;

  const SkippedFile({required this.path, required this.reason});
}
