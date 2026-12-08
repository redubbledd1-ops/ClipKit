/// File extensions treated as media when expanding a dropped folder.
/// Dropping a folder scans it for these so random non-media files
/// (docs, images, etc.) don't end up in the queue.
const mediaFileExtensions = {
  '.mp4', '.mkv', '.mov', '.avi', '.webm', '.flv', '.wmv', '.m4v',
  '.ts', '.mpg', '.mpeg', '.3gp',
  '.mp3', '.wav', '.flac', '.aac', '.ogg', '.m4a', '.wma',
};
