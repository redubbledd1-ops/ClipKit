import 'package:desktop_drop/desktop_drop.dart';
import 'package:flutter/material.dart';

/// A full-size drop target that reports dropped file paths.
class DragDropZone extends StatefulWidget {
  final void Function(List<String> paths) onFilesDropped;
  final Widget child;

  const DragDropZone({
    super.key,
    required this.onFilesDropped,
    required this.child,
  });

  @override
  State<DragDropZone> createState() => _DragDropZoneState();
}

class _DragDropZoneState extends State<DragDropZone> {
  bool _isDragging = false;

  @override
  Widget build(BuildContext context) {
    return DropTarget(
      onDragDone: (details) {
        setState(() => _isDragging = false);
        widget.onFilesDropped(details.files.map((f) => f.path).toList());
      },
      onDragEntered: (_) => setState(() => _isDragging = true),
      onDragExited: (_) => setState(() => _isDragging = false),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        decoration: BoxDecoration(
          border: Border.all(
            color: _isDragging
                ? Theme.of(context).colorScheme.primary
                : Colors.transparent,
            width: 2,
          ),
        ),
        child: widget.child,
      ),
    );
  }
}
