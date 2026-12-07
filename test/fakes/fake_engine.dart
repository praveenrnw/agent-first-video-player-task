import 'dart:async';

import 'package:claude_video_player/player/engine/player_engine.dart';
import 'package:flutter/widgets.dart';

/// Scriptable [PlayerEngine] for controller tests.
///
/// Snapshots are delivered synchronously, so a test sees the controller's
/// reaction right after [emit] without pumping the event loop.
class FakeEngine implements PlayerEngine {
  FakeEngine({
    this.duration = const Duration(minutes: 10),
    this.bufferAhead = const Duration(seconds: 30),
  });

  /// Length of the fake media.
  final Duration duration;

  /// How far past the position the fake buffer reaches after load or seek.
  Duration bufferAhead;

  /// Every engine call in order, e.g. `load 0`, `play`, `seek 70` (seconds).
  final List<String> calls = [];

  /// When set, the next `load` publishes this error instead of a ready media.
  String? loadError;

  /// When set, `load` waits for it. Lets a test inspect the loading state.
  Completer<void>? loadGate;

  EngineSnapshot _snapshot = const EngineSnapshot();
  final StreamController<EngineSnapshot> _controller =
      StreamController<EngineSnapshot>.broadcast(sync: true);

  @override
  EngineSnapshot get snapshot => _snapshot;

  @override
  Stream<EngineSnapshot> get snapshots => _controller.stream;

  /// Replaces the snapshot and notifies listeners, as a real engine would.
  void emit(EngineSnapshot next) {
    _snapshot = next;
    _controller.add(next);
  }

  /// Emits a copy of the current snapshot with the given fields changed.
  void change({
    Duration? position,
    Duration? bufferedEnd,
    bool? isPlaying,
    bool? isBuffering,
    String? errorMessage,
    bool clearError = false,
  }) {
    emit(
      _snapshot.copyWith(
        position: position,
        bufferedEnd: bufferedEnd,
        isPlaying: isPlaying,
        isBuffering: isBuffering,
        errorMessage: errorMessage,
        clearError: clearError,
      ),
    );
  }

  Duration _bufferEndFor(Duration position) {
    final end = position + bufferAhead;
    return end > duration ? duration : end;
  }

  @override
  Future<void> load(Uri url, {Duration startAt = Duration.zero}) async {
    calls.add('load ${startAt.inSeconds}');
    final gate = loadGate;
    if (gate != null) await gate.future;
    final error = loadError;
    if (error != null) {
      emit(_snapshot.copyWith(errorMessage: error));
      return;
    }
    emit(
      EngineSnapshot(
        initialized: true,
        position: startAt,
        duration: duration,
        bufferedEnd: _bufferEndFor(startAt),
      ),
    );
  }

  @override
  Future<void> play() async {
    calls.add('play');
    change(isPlaying: true);
  }

  @override
  Future<void> pause() async {
    calls.add('pause');
    change(isPlaying: false);
  }

  @override
  Future<void> seekTo(Duration position) async {
    calls.add('seek ${position.inSeconds}');
    change(position: position, bufferedEnd: _bufferEndFor(position));
  }

  @override
  Widget buildView() => const SizedBox.shrink();

  @override
  Future<void> dispose() async {
    calls.add('dispose');
    await _controller.close();
  }
}
