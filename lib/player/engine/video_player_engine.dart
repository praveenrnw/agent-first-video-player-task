import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:video_player/video_player.dart';

import 'player_engine.dart';

/// [PlayerEngine] backed by the `video_player` package.
///
/// On web this wraps an HTML `<video>` element, so the browser owns the
/// network buffering; we only observe it through `value.buffered`.
class VideoPlayerEngine implements PlayerEngine {
  VideoPlayerEngine({this.loadTimeout = const Duration(seconds: 20)});

  /// A load that has not produced metadata after this long counts as failed.
  /// Without it a dead network can leave `initialize()` pending forever.
  final Duration loadTimeout;

  /// Slack when deciding whether a buffered range "contains" the position.
  static const Duration _rangeSlack = Duration(milliseconds: 500);

  /// How often to ask the backend for fresh buffered ranges.
  ///
  /// On web, `video_player` refreshes `value.buffered` only when the position
  /// is read, and its own position timer runs only while playing. Without this
  /// poll the buffered range goes stale while paused, and the reconnect logic
  /// would think the buffer is empty when playback starts.
  static const Duration _bufferPollInterval = Duration(milliseconds: 500);

  final StreamController<EngineSnapshot> _snapshots =
      StreamController<EngineSnapshot>.broadcast();
  final ValueNotifier<VideoPlayerController?> _active =
      ValueNotifier<VideoPlayerController?>(null);

  EngineSnapshot _snapshot = const EngineSnapshot();
  Timer? _bufferPoll;
  int _generation = 0;
  bool _disposed = false;

  @override
  EngineSnapshot get snapshot => _snapshot;

  @override
  Stream<EngineSnapshot> get snapshots => _snapshots.stream;

  @override
  Future<void> load(Uri url, {Duration startAt = Duration.zero}) async {
    final generation = ++_generation;
    await _release();
    if (_disposed || generation != _generation) return;
    _publish(const EngineSnapshot());

    final controller = VideoPlayerController.networkUrl(url);
    try {
      await controller.initialize().timeout(loadTimeout);
    } on Object catch (error) {
      await controller.dispose();
      if (_disposed || generation != _generation) return;
      _publish(EngineSnapshot(errorMessage: 'Load failed: $error'));
      return;
    }
    if (_disposed || generation != _generation) {
      await controller.dispose();
      return;
    }

    _active.value = controller;
    controller.addListener(_onControllerChange);
    _bufferPoll = Timer.periodic(
      _bufferPollInterval,
      (_) => unawaited(_active.value?.position),
    );
    if (startAt > Duration.zero) {
      await controller.seekTo(startAt);
    }
    _onControllerChange();
  }

  @override
  Future<void> play() async => _active.value?.play();

  @override
  Future<void> pause() async => _active.value?.pause();

  @override
  Future<void> seekTo(Duration position) async =>
      _active.value?.seekTo(position);

  @override
  Widget buildView() {
    return ValueListenableBuilder<VideoPlayerController?>(
      valueListenable: _active,
      builder: (context, controller, _) {
        if (controller == null) {
          return const ColoredBox(color: Color(0xFF000000));
        }
        return ColoredBox(
          color: const Color(0xFF000000),
          child: Center(
            child: AspectRatio(
              aspectRatio: controller.value.aspectRatio,
              child: VideoPlayer(controller),
            ),
          ),
        );
      },
    );
  }

  @override
  Future<void> dispose() async {
    _disposed = true;
    _generation++;
    await _release();
    _active.dispose();
    await _snapshots.close();
  }

  Future<void> _release() async {
    _bufferPoll?.cancel();
    _bufferPoll = null;
    final controller = _active.value;
    if (controller == null) return;
    _active.value = null;
    controller.removeListener(_onControllerChange);
    await controller.dispose();
  }

  void _onControllerChange() {
    final controller = _active.value;
    if (controller == null) return;
    final value = controller.value;
    _publish(
      EngineSnapshot(
        initialized: value.isInitialized,
        position: value.position,
        duration: value.duration,
        bufferedEnd: _bufferedEndFor(value),
        isPlaying: value.isPlaying,
        isBuffering: value.isBuffering,
        errorMessage: value.hasError
            ? (value.errorDescription ?? 'Playback error')
            : null,
      ),
    );
  }

  Duration _bufferedEndFor(VideoPlayerValue value) {
    var end = value.position;
    for (final range in value.buffered) {
      final containsPosition =
          range.start <= value.position + _rangeSlack &&
          range.end >= value.position;
      if (containsPosition && range.end > end) end = range.end;
    }
    return end;
  }

  void _publish(EngineSnapshot snapshot) {
    if (_snapshots.isClosed) return;
    _snapshot = snapshot;
    _snapshots.add(snapshot);
  }
}
