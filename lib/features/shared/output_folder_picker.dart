import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

/// Lets the user pick an output folder; shows a hint about the default
/// when none is chosen: a "Result" subfolder next to each source file
/// (created on demand), so outputs never land in or clutter the original
/// folder, and the source is never overwritten.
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
            outputDir ?? "Output: a 'Result' folder next to each source file",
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
