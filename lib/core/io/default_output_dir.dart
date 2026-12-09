import 'dart:io';

import 'package:path/path.dart' as p;

/// Resolves the folder a job should write into: the user's explicit
/// [outputDir] if they picked one via "Choose folder", otherwise a
/// "Result" subfolder next to the source file (created if it doesn't
/// exist yet), so ClipKit's outputs don't just pile up next to the
/// originals by default.
String resolveOutputDir(String inputPath, String? outputDir) {
  if (outputDir != null) return outputDir;
  final resultDir = p.join(p.dirname(inputPath), 'Result');
  Directory(resultDir).createSync(recursive: true);
  return resultDir;
}
