import 'package:flutter/foundation.dart';

import 'package:claude_video_player/player/state/player_status.dart';

/// Everything the UI needs to draw the player. Immutable.
@immutable
class PlayerState {
  const PlayerState({
    this.status = PlayerStatus.idle,
    this.position = Duration.zero,
    this.duration = Duration.zero,
    this.bufferedEnd = Duration.zero,
    this.networkOnline = true,
    this.wantPlaying = false,
    this.reconnectAttempt = 0,
    this.errorMessage,
  });

  /// What is shown to the user.
  final PlayerStatus status;

  final Duration position;

  /// Total media length. Zero until loaded.
  final Duration duration;

  /// End of the buffered range that contains [position].
  final Duration bufferedEnd;

  /// Debounced reachability, shown as a separate network chip.
  final bool networkOnline;

  /// What the user asked for. Kept apart from [status] so a drop while paused
  /// is not mistaken for a drop while playing.
  final bool wantPlaying;

  /// Retry number while reconnecting (1 for the first retry), else 0.
  final int reconnectAttempt;

  /// Last failure reason, if any.
  final String? errorMessage;

  /// Buffered time past [position]; never negative.
  Duration get bufferedAhead {
    final ahead = bufferedEnd - position;
    return ahead.isNegative ? Duration.zero : ahead;
  }

  PlayerState copyWith({
    PlayerStatus? status,
    Duration? position,
    Duration? duration,
    Duration? bufferedEnd,
    bool? networkOnline,
    bool? wantPlaying,
    int? reconnectAttempt,
    String? errorMessage,
    bool clearError = false,
  }) {
    return PlayerState(
      status: status ?? this.status,
      position: position ?? this.position,
      duration: duration ?? this.duration,
      bufferedEnd: bufferedEnd ?? this.bufferedEnd,
      networkOnline: networkOnline ?? this.networkOnline,
      wantPlaying: wantPlaying ?? this.wantPlaying,
      reconnectAttempt: reconnectAttempt ?? this.reconnectAttempt,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
    );
  }
}
