import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

/// Lets the user pick an output folder; shows "next to source file" when
/// none is chosen, since that's ClipKit's default (never overwrite source).
class OutputFolderPicker extends StatelessWidget {
  final String? outputDir;
  final void Function(String? path) onChanged;

  const OutputFolderPicker({
    super.key,
    required this.outputDir,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: Text(
            outputDir ?? 'Output: next to source file',
            overflow: TextOverflow.ellipsis,
          ),
        ),
        TextButton(
          onPressed: () async {
            // Windows desktop needs a real filesystem path to hand to
            // ffmpeg, not the content:// URI pickDirectory() returns.
            // ignore: deprecated_member_use
            final path = await FilePicker.getDirectoryPath();
            if (path != null) onChanged(path);
          },
          child: const Text('Choose folder'),
        ),
        if (outputDir != null)
          IconButton(
            icon: const Icon(Icons.clear),
            tooltip: 'Reset to default',
            onPressed: () => onChanged(null),
          ),
      ],
    );
  }
}
