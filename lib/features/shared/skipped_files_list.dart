import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;

import '../../core/models/skipped_file.dart';

/// Persistent list of files that couldn't be added to the queue, with a
/// "Clear" action. Collapses to nothing when there's nothing to show.
class SkippedFilesList extends StatelessWidget {
  final List<SkippedFile> skippedFiles;
  final VoidCallback onClear;

  const SkippedFilesList({
    super.key,
    required this.skippedFiles,
    required this.onClear,
  });

  @override
  Widget build(BuildContext context) {
    if (skippedFiles.isEmpty) return const SizedBox.shrink();

    final errorColor = Theme.of(context).colorScheme.error;

    return Card(
      color: errorColor.withValues(alpha: 0.08),
      margin: const EdgeInsets.only(bottom: 8),
      child: Padding(
        padding: const EdgeInsets.all(8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Icon(Icons.error_outline, color: errorColor, size: 18),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    '${skippedFiles.length} file(s) skipped',
                    style: TextStyle(color: errorColor),
                  ),
                ),
                TextButton(onPressed: onClear, child: const Text('Clear')),
              ],
            ),
            for (final skipped in skippedFiles)
              Padding(
                padding: const EdgeInsets.only(left: 26, top: 2),
                child: Text(
                  '${p.basename(skipped.path)}: ${skipped.reason}',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ),
          ],
        ),
      ),
    );
  }
}
