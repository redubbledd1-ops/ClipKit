import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;

import '../../core/models/job.dart';
import '../../core/models/job_status.dart';

class JobListTile extends StatelessWidget {
  final Job job;
  final VoidCallback onCancel;

  /// Position in the reorderable list, needed only to show a drag
  /// handle for still-queued jobs. Omit when the list isn't
  /// reorderable (e.g. inside a plain ListView).
  final int? index;

  const JobListTile({
    super.key,
    required this.job,
    required this.onCancel,
    this.index,
  });

  @override
  Widget build(BuildContext context) {
    return ListTile(
      title: Text(p.basename(job.inputPath)),
      subtitle: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          _buildStatusLine(context),
          if (job.note != null)
            Text(
              job.note!,
              style: Theme.of(context).textTheme.bodySmall,
            ),
        ],
      ),
      trailing: _buildTrailing(context),
    );
  }

  Widget _buildStatusLine(BuildContext context) {
    switch (job.status) {
      case JobStatus.queued:
        return const Text('Queued');
      case JobStatus.running:
        return LinearProgressIndicator(value: job.progress);
      case JobStatus.done:
        return const Text('Done');
      case JobStatus.error:
        return Text(
          job.errorMessage ?? 'Error',
          style: TextStyle(color: Theme.of(context).colorScheme.error),
        );
      case JobStatus.cancelled:
        return const Text('Cancelled');
    }
  }

  Widget? _buildTrailing(BuildContext context) {
    if (job.status == JobStatus.queued) {
      return Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (index != null)
            ReorderableDragStartListener(
              index: index!,
              child: const Padding(
                padding: EdgeInsets.symmetric(horizontal: 4),
                child: Icon(Icons.drag_handle),
              ),
            ),
          IconButton(
            icon: const Icon(Icons.close),
            tooltip: 'Cancel',
            onPressed: onCancel,
          ),
        ],
      );
    }
    if (job.status == JobStatus.running) {
      return IconButton(
        icon: const Icon(Icons.close),
        tooltip: 'Cancel',
        onPressed: onCancel,
      );
    }
    if (job.status == JobStatus.done) {
      return const Icon(Icons.check_circle, color: Colors.greenAccent);
    }
    if (job.status == JobStatus.error) {
      return Icon(Icons.error, color: Theme.of(context).colorScheme.error);
    }
    return null;
  }
}
