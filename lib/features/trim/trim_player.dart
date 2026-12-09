import 'package:flutter/material.dart';
import 'package:media_kit/media_kit.dart';
import 'package:media_kit_video/media_kit_video.dart';

/// Imperative handle to a [TrimPlayer] so the screen around it can seek,
/// play/pause and read the current position without threading that
/// state through a rebuild -- the same pattern as [TextEditingController].
class TrimPlayerController {
  _TrimPlayerState? _state;

  void _attach(_TrimPlayerState state) => _state = state;
  void _detach(_TrimPlayerState state) {
    if (identical(_state, state)) _state = null;
  }

  Duration get position => _state?._position ?? Duration.zero;
  bool get isPlaying => _state?._playing ?? false;

  void seek(Duration d) => _state?._player.seek(d);
  void play() => _state?._player.play();
  void pause() => _state?._player.pause();

  void playPause() {
    final state = _state;
    if (state == null) return;
    state._playing ? state._player.pause() : state._player.play();
  }
}

/// Plays a file with real video (when it has a video track) and audible
/// audio, so the user can scrub to an exact moment by eye and ear instead
/// of only guessing from a static thumbnail.
class TrimPlayer extends StatefulWidget {
  final String path;
  final TrimPlayerController controller;
  final ValueChanged<Duration>? onDurationKnown;
  final ValueChanged<Duration>? onPositionChanged;
  final ValueChanged<bool>? onPlayingChanged;

  const TrimPlayer({
    super.key,
    required this.path,
    required this.controller,
    this.onDurationKnown,
    this.onPositionChanged,
    this.onPlayingChanged,
  });

  @override
  State<TrimPlayer> createState() => _TrimPlayerState();
}

class _TrimPlayerState extends State<TrimPlayer> {
  late final Player _player = Player();
  late final VideoController _videoController = VideoController(_player);

  Duration _position = Duration.zero;
  bool _playing = false;
  bool _hasVideo = true;

  @override
  void initState() {
    super.initState();
    widget.controller._attach(this);
    _open(widget.path);

    _player.stream.position.listen((p) {
      _position = p;
      widget.onPositionChanged?.call(p);
    });
    _player.stream.duration.listen((d) => widget.onDurationKnown?.call(d));
    _player.stream.playing.listen((p) {
      if (mounted) setState(() => _playing = p);
      widget.onPlayingChanged?.call(p);
    });
    _player.stream.tracks.listen((tracks) {
      // media_kit always includes a "no video" sentinel track; a real
      // video stream means there's more than just that one entry.
      final hasVideo = tracks.video.length > 1;
      if (mounted && hasVideo != _hasVideo) setState(() => _hasVideo = hasVideo);
    });
  }

  Future<void> _open(String path) async {
    await _player.open(Media(path), play: false);
  }

  @override
  void didUpdateWidget(covariant TrimPlayer oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller._detach(this);
      widget.controller._attach(this);
    }
    if (oldWidget.path != widget.path) {
      _open(widget.path);
    }
  }

  @override
  void dispose() {
    widget.controller._detach(this);
    _player.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!_hasVideo) {
      return Container(
        color: Colors.black,
        alignment: Alignment.center,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.audiotrack,
                size: 64, color: Colors.white.withValues(alpha: 0.7)),
            const SizedBox(height: 8),
            Text(
              _playing ? 'Playing audio…' : 'Audio only',
              style: const TextStyle(color: Colors.white70),
            ),
          ],
        ),
      );
    }
    return Video(controller: _videoController, controls: NoVideoControls);
  }
}
