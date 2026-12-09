import 'package:flutter/foundation.dart';

/// The shared pool of dropped files that Convert/Compress/Crop all work
/// from. Dropping a file adds it here once; each tool then queues
/// whatever's selected with its own settings, so the same file can get
/// more than one action without dropping it again.
class MediaLibrary extends ChangeNotifier {
  final List<String> _files = [];
  final Set<String> _selected = {};

  List<String> get files => List.unmodifiable(_files);
  Set<String> get selected => Set.unmodifiable(_selected);

  /// New files are selected by default, so a plain drag & drop is ready to
  /// queue right away; already-known files keep whatever selection they had.
  void addFiles(List<String> paths) {
    for (final path in paths) {
      if (!_files.contains(path)) {
        _files.add(path);
        _selected.add(path);
      }
    }
    notifyListeners();
  }

  void removeFile(String path) {
    _files.remove(path);
    _selected.remove(path);
    notifyListeners();
  }

  void toggleSelected(String path) {
    if (!_selected.add(path)) _selected.remove(path);
    notifyListeners();
  }

  void selectAll() {
    _selected
      ..clear()
      ..addAll(_files);
    notifyListeners();
  }

  void clearSelection() {
    _selected.clear();
    notifyListeners();
  }

  void clearAll() {
    _files.clear();
    _selected.clear();
    notifyListeners();
  }
}
