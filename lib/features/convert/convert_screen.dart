import 'package:flutter/material.dart';

/// Batch convert tool: drag & drop files -> queue -> start.
/// TODO: drag & drop zone, job list, progress per job.
class ConvertScreen extends StatelessWidget {
  const ConvertScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('ClipKit')),
      body: const Center(
        child: Text('Drag & drop files here to convert'),
      ),
    );
  }
}
