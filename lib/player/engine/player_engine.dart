import 'package:flutter/widgets.dart';

/// What the engine reports about the media right now.
///
/// Immutable. Engines publish a new snapshot whenever anything changes.
@immutable
class EngineSnapshot {
  const EngineSnapshot({
    this.initialized = false,
    this.position = Duration.zero,
    this.duration = Duration.zero,
    this.bufferedEnd = Duration.zero,
    this.isPlaying = false,
    this.isBuffering = false,
    this.errorMessage,
  });

  /// True once the media has loaded far enough to know its duration.
  final bool initialized;

  /// Current playback position.
  final Duration position;

  /// Total media length. Zero until [initialized].
  final Duration duration;

  /// End of the buffered range that contains [position]. Equal to [position]
  /// (or lower) when nothing is buffered ahead.
  final Duration bufferedEnd;

  /// True while the engine is actually advancing, not just asked to play.
  final bool isPlaying;

  /// True while the engine is stalled waiting for data.
  final bool isBuffering;

  /// Non-null when the engine is in an error state and must be reloaded.
  final String? errorMessage;

  bool get hasError => errorMessage != null;

  EngineSnapshot copyWith({
    bool? initialized,
    Duration? position,
    Duration? duration,
    Duration? bufferedEnd,
    bool? isPlaying,
    bool? isBuffering,
    String? errorMessage,
    bool clearError = false,
  }) {
    return EngineSnapshot(
      initialized: initialized ?? this.initialized,
      position: position ?? this.position,
      duration: duration ?? this.duration,
      bufferedEnd: bufferedEnd ?? this.bufferedEnd,
      isPlaying: isPlaying ?? this.isPlaying,
      isBuffering: isBuffering ?? this.isBuffering,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
    );
  }
}

/// The only way the rest of the app touches a media backend.
///
/// Platform code (video_player today, anything else later) lives behind this
/// interface so the reconnect logic can be tested with a fake.
abstract interface class PlayerEngine {
  /// Latest snapshot. Safe to read at any time.
  EngineSnapshot get snapshot;

  /// Emits a snapshot on every change. Broadcast stream.
  Stream<EngineSnapshot> get snapshots;

  /// Loads [url] and seeks to [startAt]. Replaces any earlier source.
  ///
  /// Does not throw on a failed load: it publishes a snapshot with
  /// [EngineSnapshot.errorMessage] set instead.
  Future<void> load(Uri url, {Duration startAt = Duration.zero});

  Future<void> play();

  Future<void> pause();

  Future<void> seekTo(Duration position);

  /// The video surface. Builds an empty box until a source is loaded.
  Widget buildView();

  Future<void> dispose();
}
