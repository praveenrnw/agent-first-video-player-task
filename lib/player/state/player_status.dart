/// What the player shows the user right now.
///
/// This is the displayed status. What the user asked for (play or not) is kept
/// apart in `PlayerState.wantPlaying`.
enum PlayerStatus {
  /// Nothing loaded yet.
  idle,

  /// Opening the source, waiting for the first usable frame.
  loading,

  /// Advancing. Stays here during a network drop while buffer is left.
  playing,

  /// Paused by the user.
  paused,

  /// Stopped by the user: position is 0 and playback is off.
  stopped,

  /// Playing was requested but the engine is waiting for data and the
  /// network is fine.
  buffering,

  /// Playback needs data (buffer used up, or the engine errored) and the
  /// network is down or being retried.
  reconnecting,

  /// The probe says unreachable while not playing (paused, stopped or idle).
  offline,

  /// Reconnecting gave up after the timeout. The user can retry.
  failed,
}
