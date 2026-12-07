import 'dart:async';

import '../core/reconnect_config.dart';
import 'network_probe.dart';

/// Turns noisy probe results into a stable reachable / unreachable signal.
///
/// The confirmed state flips only after [ReconnectConfig.debounceCount]
/// consecutive probes disagree with it, so a flapping link emits nothing.
/// [changes] emits the new state on each flip; it never repeats a value.
class ReachabilityMonitor {
  ReachabilityMonitor({
    required this._probe,
    this._config = const ReconnectConfig(),
    bool initiallyReachable = true,
  }) : _reachable = initiallyReachable;

  final NetworkProbe _probe;
  final ReconnectConfig _config;
  final StreamController<bool> _changes = StreamController<bool>.broadcast();

  bool _reachable;
  int _disagreeing = 0;
  Timer? _timer;
  Future<bool>? _inFlight;
  bool _disposed = false;

  /// The confirmed state. Starts optimistic: the app has just loaded a video.
  bool get isReachable => _reachable;

  /// Whether periodic probing is running.
  bool get isRunning => _timer != null;

  /// Confirmed state flips, one event per flip.
  Stream<bool> get changes => _changes.stream;

  /// Starts probing every [ReconnectConfig.probeInterval]. Safe to call twice.
  void start() {
    if (_disposed || _timer != null) return;
    _timer = Timer.periodic(_config.probeInterval, (_) => checkNow());
  }

  /// Stops periodic probing. A probe already in flight still completes.
  void stop() {
    _timer?.cancel();
    _timer = null;
  }

  /// Probes now and returns the raw result of that probe.
  ///
  /// The result also counts toward debouncing, so it can confirm a flip.
  /// Calls made while a probe is running share that probe.
  Future<bool> checkNow() => _inFlight ??= _runProbe();

  Future<bool> _runProbe() async {
    // Yield first so `_inFlight` is assigned before this can finish, even if
    // the probe throws synchronously.
    await Future<void>.value();
    bool result;
    try {
      result = await _probe.check();
    } catch (_) {
      result = false; // The probe contract says no throws; stay safe anyway.
    } finally {
      _inFlight = null;
    }
    if (!_disposed) _record(result);
    return result;
  }

  void _record(bool result) {
    if (result == _reachable) {
      _disagreeing = 0;
      return;
    }
    _disagreeing++;
    if (_disagreeing >= _config.debounceCount) {
      _disagreeing = 0;
      _reachable = result;
      _changes.add(result);
    }
  }

  void dispose() {
    _disposed = true;
    stop();
    _changes.close();
  }
}
