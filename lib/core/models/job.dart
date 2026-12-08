import 'job_status.dart';

/// One item in the processing queue: an input file, the ffmpeg arguments
/// to run on it, and where it writes its output.
class Job {
  final String id;
  final String inputPath;
  final String outputPath;
  final List<String> ffmpegArgs;
  final Duration totalDuration; // from ffprobe, used to turn out_time into %

  JobStatus status;
  double progress; // 0.0 - 1.0
  String? errorMessage;
  String? note; // e.g. "Re-encoding: vp8 not supported in mp4"

  Job({
    required this.id,
    required this.inputPath,
    required this.outputPath,
    required this.ffmpegArgs,
    this.totalDuration = Duration.zero,
    this.status = JobStatus.queued,
    this.progress = 0.0,
    this.errorMessage,
    this.note,
  });
}
