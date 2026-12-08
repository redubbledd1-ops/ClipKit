import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;

import '../../core/library/media_library.dart';
import 'drag_drop_zone.dart';

/// Shows the shared [MediaLibrary]: drop files in, check which ones the
/// current tool's "Add to queue" should act on. Checking stays whatever
/// a file already was when switching tabs, so the same selection can be
/// queued through more than one tool in a row.
class MediaLibraryPanel extends StatelessWidget {
  final MediaLibrary library;

  const MediaLibraryPanel({super.key, required this.library});

  @override
  Widget build(BuildContext context) {
    final files = library.files;
    final selected = library.selected;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                '${files.length} file(s), ${selected.length} selected',
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ),
          ],
        ),
        Wrap(
          spacing: 4,
          children: [
            TextButton(
              onPressed: files.isEmpty ? null : library.selectAll,
              child: const Text('Select all'),
            ),
            TextButton(
              onPressed: selected.isEmpty ? null : library.clearSelection,
              child: const Text('Deselect'),
            ),
            TextButton(
              onPressed: files.isEmpty ? null : library.clearAll,
              child: const Text('Clear all'),
            ),
          ],
        ),
        const Divider(height: 8),
        Expanded(
          child: DragDropZone(
            onFilesDropped: library.addFiles,
            child: files.isEmpty
                ? Center(
                    child: Text(
                      'Drag & drop files here',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                  )
                : ListView.builder(
                    itemCount: files.length,
                    itemBuilder: (context, index) {
                      final path = files[index];
                      return CheckboxListTile(
                        dense: true,
                        value: selected.contains(path),
                        onChanged: (_) => library.toggleSelected(path),
                        title: Text(
                          p.basename(path),
                          overflow: TextOverflow.ellipsis,
                        ),
                        secondary: IconButton(
                          icon: const Icon(Icons.close),
                          onPressed: () => library.removeFile(path),
                        ),
                      );
                    },
                  ),
          ),
        ),
      ],
    );
  }
}
