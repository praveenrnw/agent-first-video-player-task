import 'package:flutter/foundation.dart';

/// Tunables for network-drop handling.
///
/// Const so tests can pass much smaller values than the real app uses.
@immutable
class ReconnectConfig {
  const ReconnectConfig({
    this.probeInterval = const Duration(seconds: 2),
    this.debounceCount = 2,
    this.backoff = const [
      Duration(seconds: 1),
      Duration(seconds: 2),
      Duration(seconds: 4),
      Duration(seconds: 8),
      Duration(seconds: 15),
    ],
    this.reconnectTimeout = const Duration(seconds: 60),
    this.lowBufferThreshold = const Duration(seconds: 2),
  }) : assert(debounceCount >= 1, 'debounceCount must be at least 1');

  /// Time between reachability probes.
  final Duration probeInterval;

  /// Consecutive agreeing probes needed before reachability flips.
  final int debounceCount;

  /// Delay before each retry. The last entry repeats once the list runs out.
  final List<Duration> backoff;

  /// How long reconnecting may last before the status becomes `failed`.
  final Duration reconnectTimeout;

  /// Buffered-ahead time at or below which playback counts as out of buffer.
  final Duration lowBufferThreshold;

  /// Delay before retry [attempt], counting from 1 (the first retry).
  ///
  /// Attempts below 1 use the first delay; attempts past the end of [backoff]
  /// use the last one.
  Duration backoffFor(int attempt) {
    assert(backoff.isNotEmpty, 'backoff needs at least one delay');
    final index = (attempt - 1).clamp(0, backoff.length - 1);
    return backoff[index];
  }
}
