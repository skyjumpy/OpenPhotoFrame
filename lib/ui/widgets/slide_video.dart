import 'dart:async';
import 'dart:io';
import 'package:flutter/widgets.dart';
import 'package:logging/logging.dart';
import 'package:video_player/video_player.dart';

enum SlideVideoState { loading, ready, finished, failed }

/// Plays the video of a slide once, without sound.
///
/// Always ends up [SlideVideoState.finished] or [SlideVideoState.failed], also
/// if the video hangs, so the slideshow never gets stuck on it.
class SlideVideo {
  SlideVideo(this.file, {required this.onStateChanged})
    : _controller = VideoPlayerController.file(
        file,
        videoPlayerOptions: VideoPlayerOptions(mixWithOthers: true),
      );

  static final _log = Logger('SlideVideo');

  /// How long opening the video, or a standstill while it plays, may take.
  static const stallTimeout = Duration(seconds: 12);

  static const _releaseTimeout = Duration(seconds: 5);

  final File file;
  final VoidCallback onStateChanged;
  final VideoPlayerController _controller;

  SlideVideoState _state = SlideVideoState.loading;
  bool _shouldPlay = false;
  bool _released = false;
  Timer? _stallTimer;
  Duration _lastPosition = Duration.zero;

  SlideVideoState get state => _state;

  /// Time until the end. Only known once the video is ready.
  Duration get remaining => _controller.value.duration - _controller.value.position;

  Duration get duration => _controller.value.duration;

  Size get size => _controller.value.size;

  /// Opens the video and starts it, unless [pause] was called meanwhile.
  Future<void> open() async {
    _shouldPlay = true;
    _restartStallTimer();
    try {
      await _controller.setVolume(0);
      await _controller.initialize();
      if (_released || _state != SlideVideoState.loading) return;
      if (_controller.value.size.isEmpty) throw StateError('no picture');
      _controller.addListener(_onPlayerChanged);
      _setState(SlideVideoState.ready);
      if (_shouldPlay) play();
    } catch (e) {
      _fail(e);
    }
  }

  void play() {
    _shouldPlay = true;
    if (_state != SlideVideoState.ready || _released) return;
    _restartStallTimer();
    unawaited(_controller.play().catchError(_fail));
  }

  void pause() {
    _shouldPlay = false;
    if (_state != SlideVideoState.ready || _released) return;
    _stallTimer?.cancel();
    unawaited(_controller.pause().catchError(_fail));
  }

  /// Frees the video decoder. Devices often have only one that is fast enough.
  Future<void> release() async {
    if (_released) return;
    _released = true;
    _stallTimer?.cancel();
    _controller.removeListener(_onPlayerChanged);
    try {
      // Never completes if the player could not even be created
      await _controller.dispose().timeout(_releaseTimeout);
    } catch (e) {
      _log.warning('Could not close ${file.path}: $e');
    }
  }

  void _onPlayerChanged() {
    if (_state != SlideVideoState.ready) return;
    final value = _controller.value;
    if (value.hasError) {
      _fail(value.errorDescription);
    } else if (value.isCompleted) {
      _stallTimer?.cancel();
      _setState(SlideVideoState.finished);
    } else if (_shouldPlay && value.position != _lastPosition) {
      _lastPosition = value.position;
      _restartStallTimer();
    }
  }

  void _restartStallTimer() {
    _stallTimer?.cancel();
    _stallTimer = Timer(stallTimeout, () => _fail('it does not move on'));
  }

  void _fail(Object? reason) {
    if (_released ||
        _state == SlideVideoState.finished ||
        _state == SlideVideoState.failed) {
      return;
    }
    _log.warning('Cannot play ${file.path}: $reason');
    _stallTimer?.cancel();
    _setState(SlideVideoState.failed);
  }

  void _setState(SlideVideoState state) {
    _state = state;
    if (!_released) onStateChanged();
  }

  Widget buildPicture({
    required BoxFit fit,
    Alignment alignment = Alignment.center,
  }) => FittedBox(
    fit: fit,
    alignment: alignment,
    clipBehavior: Clip.hardEdge,
    child: SizedBox.fromSize(size: size, child: VideoPlayer(_controller)),
  );
}
