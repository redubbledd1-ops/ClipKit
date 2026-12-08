import 'package:flutter/foundation.dart';

import '../ffmpeg/ffmpeg_service.dart';
import '../models/job.dart';
import '../models/job_status.dart';

/// Holds the batch of [Job]s and runs them one at a time through
/// [FfmpegService], notifying listeners (the UI) as each job's
/// status/progress changes.
class JobQueue extends ChangeNotifier {
  final FfmpegService _ffmpegService;
  final List<Job> _jobs = [];

  bool _isRunning = false;
  FfmpegRun? _currentRun;
  Job? _currentJob;

  JobQueue({FfmpegService? ffmpegService})
      : _ffmpegService = ffmpegService ?? FfmpegService();

  List<Job> get jobs => List.unmodifiable(_jobs);
  bool get isRunning => _isRunning;

  void addJob(Job job) {
    _jobs.add(job);
    notifyListeners();
  }

  void removeJob(String jobId) {
    _jobs.removeWhere((j) => j.id == jobId && j.status == JobStatus.queued);
    notifyListeners();
  }

  /// Drops every job in a terminal state (done/error/cancelled), keeping
  /// queued and running jobs untouched.
  void clearFinished() {
    _jobs.removeWhere((j) => j.status == JobStatus.done ||
        j.status == JobStatus.error ||
        j.status == JobStatus.cancelled);
    notifyListeners();
  }

  bool get hasFinishedJobs => _jobs.any((j) =>
      j.status == JobStatus.done ||
      j.status == JobStatus.error ||
      j.status == JobStatus.cancelled);

  /// Moves a still-queued job to a new position. No-op for a job that's
  /// already running or finished, so the running/done order can't be
  /// disturbed mid-batch.
  void reorder(int oldIndex, int newIndex) {
    if (oldIndex < 0 || oldIndex >= _jobs.length) return;
    if (_jobs[oldIndex].status != JobStatus.queued) return;

    final job = _jobs.removeAt(oldIndex);
    _jobs.insert(newIndex, job);
    notifyListeners();
  }

  /// Runs all queued jobs sequentially. Safe to call again after it
  /// finishes to pick up newly added jobs.
  Future<void> start() async {
    if (_isRunning) return;
    _isRunning = true;
    notifyListeners();

    for (final job in _jobs) {
      if (job.status != JobStatus.queued) continue;
      await _runJob(job);
    }

    _isRunning = false;
    notifyListeners();
  }

  Future<void> _runJob(Job job) async {
    job.status = JobStatus.running;
    _currentJob = job;
    notifyListeners();

    try {
      final run = await _ffmpegService.run(job.ffmpegArgs);
      _currentRun = run;

      run.progress.listen((update) {
        if (job.totalDuration > Duration.zero) {
          job.progress = (update.outTime.inMilliseconds /
                  job.totalDuration.inMilliseconds)
              .clamp(0.0, 1.0);
        }
        notifyListeners();
      });

      final exitCode = await run.exitCode;
      if (job.status == JobStatus.cancelled) {
        // already handled in cancelJob()
      } else if (exitCode == 0) {
        job.status = JobStatus.done;
        job.progress = 1.0;
      } else {
        job.status = JobStatus.error;
        job.errorMessage = 'ffmpeg exited with code $exitCode';
      }
    } catch (e) {
      job.status = JobStatus.error;
      job.errorMessage = e.toString();
    } finally {
      _currentRun = null;
      _currentJob = null;
      notifyListeners();
    }
  }

  void cancelJob(Job job) {
    if (_currentJob == job && _currentRun != null) {
      job.status = JobStatus.cancelled;
      _currentRun!.cancel();
    } else if (job.status == JobStatus.queued) {
      job.status = JobStatus.cancelled;
    }
    notifyListeners();
  }
}
