import 'dart:io';

import 'package:path/path.dart' as p;

import '../models/media_extensions.dart';

/// Expands a list of dropped paths: files pass through unchanged,
/// directories are scanned (recursively) for media files.
Future<List<String>> expandDroppedPaths(List<String> rawPaths) async {
  final expanded = <String>[];
  for (final path in rawPaths) {
    final type = await FileSystemEntity.type(path);
    if (type == FileSystemEntityType.directory) {
      expanded.addAll(await _collectMediaFiles(path));
    } else {
      expanded.add(path);
    }
  }
  return expanded;
}

Future<List<String>> _collectMediaFiles(String dirPath) async {
  final results = <String>[];
  try {
    await for (final entity
        in Directory(dirPath).list(recursive: true, followLinks: false)) {
      if (entity is File &&
          mediaFileExtensions.contains(p.extension(entity.path).toLowerCase())) {
        results.add(entity.path);
      }
    }
  } catch (_) {
    // Permission errors etc. on individual entries -- skip what we
    // couldn't read rather than failing the whole drop.
  }
  results.sort();
  return results;
}
