import 'dart:async';

import 'package:flutter/widgets.dart';

import '../../core/reconnect_config.dart';
import '../../network/reachability_monitor.dart';
import '../engine/player_engine.dart';
import '../state/player_state.dart';
import '../state/player_status.dart';

/// Drives one [PlayerEngine] and publishes a [PlayerState] for the UI.
///
/// What the user asked for (`_wantPlaying`, `_stopped`) is stored here, apart
/// from what the engine reports, and the shown status is derived from both.
///
/// Recovery starts when playback needs data it cannot get:
/// - the engine is in an error state (it must be reloaded), or
/// - the user wants to play, the confirmed network state is down, and the
///   buffer is used up.
/// A drop while the buffer still has data changes only `networkOnline`.
///
/// While recovering, a retry runs after each backoff delay, and at once when
/// the network is confirmed back. A retry probes first; if the host answers it
/// reloads at the last position (engine error) or plays again (healthy
/// engine). Recovery ends when playback has data again, or becomes `failed`
/// after [ReconnectConfig.reconnectTimeout]. [retry] starts it over.
///
/// The controller owns the engine and the monitor and disposes both.
class PlayerController extends ChangeNotifier {
  PlayerController({
    required this._engine,
    required this._url,
    required this._monitor,
    this._config = const ReconnectConfig(),
  }) {
    _snapshot = _engine.snapshot;
    _noteHealthy();
    _networkUp = _monitor.isReachable;
    _engineSub = _engine.snapshots.listen(_onSnapshot);
    _networkSub = _monitor.changes.listen(_onNetworkChange);
    _state = _derive();
  }

  /// Seek step used by the +/- buttons.
  static const Duration seekStep = Duration(seconds: 10);

  final PlayerEngine _engine;
  final Uri _url;
  final ReachabilityMonitor _monitor;
  final ReconnectConfig _config;
  late final StreamSubscription<EngineSnapshot> _engineSub;
  late final StreamSubscription<bool> _networkSub;

  late EngineSnapshot _snapshot;

  /// Latest snapshot from a healthy engine. While the engine is in error or
  /// reloading it reports zeros, so the UI keeps showing this instead.
  EngineSnapshot? _lastGood;
  late PlayerState _state;
  bool _loadStarted = false;
  bool _wantPlaying = false;
  bool _stopped = false;
  bool _networkUp = true;
  bool _disposed = false;

  /// Last position the engine reported while healthy; reload starts here.
  Duration _resumeAt = Duration.zero;

  bool _recovering = false;
  bool _failed = false;
  String? _failureMessage;
  int _attempt = 0;
  int _recoveryId = 0;
  bool _attemptRunning = false;
  Timer? _attemptTimer;
  Timer? _timeoutTimer;

  PlayerState get state => _state;

  /// The video surface, for the UI to place.
  Widget buildView() => _engine.buildView();

  /// Loads the source and starts watching the network. Runs once.
  Future<void> load() async {
    if (_loadStarted || _disposed) return;
    _loadStarted = true;
    _monitor.start();
    _refresh();
    await _engine.load(_url);
    if (_disposed) return;
    if (_wantPlaying && !_snapshot.hasError) await _engine.play();
  }

  Future<void> play() async {
    if (_disposed) return;
    _wantPlaying = true;
    _stopped = false;
    if (_failed) {
      retry();
      return;
    }
    _maybeEnterRecovery();
    _refresh();
    if (!_snapshot.initialized || _snapshot.hasError) return; // recovery plays
    if (_atEnd) await _engine.seekTo(Duration.zero);
    await _engine.play();
  }

  Future<void> pause() async {
    if (_disposed) return;
    _wantPlaying = false;
    _checkResolved();
    _refresh();
    if (!_snapshot.hasError) await _engine.pause();
  }

  /// Pauses and returns to the start. Status becomes `stopped`.
  Future<void> stop() async {
    if (_disposed) return;
    _wantPlaying = false;
    _stopped = true;
    _resumeAt = Duration.zero;
    _checkResolved();
    _refresh();
    if (_snapshot.hasError) return; // the reload will start at 0
    await _engine.pause();
    await _engine.seekTo(Duration.zero);
  }

  /// Moves by [delta] from the current position, kept inside the media.
  Future<void> seekBy(Duration delta) => seekTo(_shown.position + delta);

  /// Jumps to [target], kept inside `[0, duration]`.
  Future<void> seekTo(Duration target) async {
    if (_disposed || !_shown.initialized) return;
    _stopped = false;
    final clamped = _clamp(target);
    _resumeAt = clamped;
    _refresh();
    if (_snapshot.hasError) return; // the reload will start here
    await _engine.seekTo(clamped);
  }

  /// Starts recovery over after it gave up (`failed`).
  void retry() {
    if (_disposed || !_failed) return;
    _failed = false;
    _failureMessage = null;
    _startRecovery(immediate: true);
    _checkResolved();
    _refresh();
  }

  // -- engine and network events ------------------------------------------

  void _onSnapshot(EngineSnapshot next) {
    _snapshot = next;
    _noteHealthy();
    if (next.initialized && !next.hasError) _resumeAt = next.position;
    // Playback ran to the end: the engine stops itself, so drop the intent.
    if (_wantPlaying && _atEnd && !next.isPlaying) _wantPlaying = false;
    _maybeEnterRecovery();
    _checkResolved();
    _refresh();
  }

  void _onNetworkChange(bool up) {
    _networkUp = up;
    if (up) {
      _attemptNow();
    } else {
      _maybeEnterRecovery();
    }
    _refresh();
  }

  void _noteHealthy() {
    if (_snapshot.initialized && !_snapshot.hasError) _lastGood = _snapshot;
  }

  // -- recovery -------------------------------------------------------------

  void _maybeEnterRecovery() {
    if (_recovering || _failed || !_loadStarted || _disposed) return;
    final starved =
        _wantPlaying && _snapshot.initialized && !_networkUp && _outOfBuffer;
    if (_snapshot.hasError || starved) _startRecovery();
  }

  void _startRecovery({bool immediate = false}) {
    _recovering = true;
    _attempt = 1;
    final id = ++_recoveryId;
    _timeoutTimer?.cancel();
    _timeoutTimer = Timer(_config.reconnectTimeout, () => _fail(id));
    if (immediate) {
      unawaited(_runAttempt(id));
    } else {
      _scheduleAttempt(id);
    }
  }

  /// Ends recovery once the engine is healthy and, if the user wants to play,
  /// is playing with data.
  void _checkResolved() {
    if (!_recovering) return;
    final s = _snapshot;
    final done =
        s.initialized &&
        !s.hasError &&
        (!_wantPlaying || (s.isPlaying && _hasData));
    if (done) _endRecovery();
  }

  void _endRecovery() {
    _recovering = false;
    _attempt = 0;
    _recoveryId++; // invalidates any retry still in flight
    _attemptTimer?.cancel();
    _timeoutTimer?.cancel();
  }

  void _fail(int id) {
    if (!_isCurrent(id)) return;
    _endRecovery();
    _failed = true;
    _failureMessage = _snapshot.errorMessage ?? 'Could not reconnect';
    _refresh();
  }

  bool _isCurrent(int id) => !_disposed && _recovering && id == _recoveryId;

  void _scheduleAttempt(int id) {
    _attemptTimer?.cancel();
    _attemptTimer = Timer(
      _config.backoffFor(_attempt),
      () => unawaited(_runAttempt(id)),
    );
  }

  /// Network confirmed back: do not wait for the backoff delay.
  void _attemptNow() {
    if (!_recovering) return;
    _attemptTimer?.cancel();
    unawaited(_runAttempt(_recoveryId));
  }

  Future<void> _runAttempt(int id) async {
    if (_attemptRunning || !_isCurrent(id)) return;
    _attemptRunning = true;
    try {
      final reachable = await _monitor.checkNow();
      if (!_isCurrent(id)) return;
      if (reachable) await _resume();
    } finally {
      _attemptRunning = false;
    }
    if (!_isCurrent(id)) return;
    _attempt++;
    _scheduleAttempt(id);
    _refresh();
  }

  Future<void> _resume() async {
    if (_snapshot.hasError) {
      await _engine.load(_url, startAt: _resumeAt);
      if (_disposed) return;
      if (_wantPlaying && !_snapshot.hasError) await _engine.play();
    } else if (_snapshot.initialized && _wantPlaying) {
      await _engine.play();
    }
  }

  // -- derived values -------------------------------------------------------

  Duration get _ahead {
    final ahead = _snapshot.bufferedEnd - _snapshot.position;
    return ahead.isNegative ? Duration.zero : ahead;
  }

  bool get _bufferReachesEnd => _snapshot.bufferedEnd >= _snapshot.duration;

  /// The engine is stalled or about to be.
  bool get _outOfBuffer =>
      _snapshot.isBuffering ||
      (!_bufferReachesEnd && _ahead <= _config.lowBufferThreshold);

  /// Enough data to keep playing.
  bool get _hasData =>
      !_snapshot.isBuffering &&
      (_bufferReachesEnd || _ahead > _config.lowBufferThreshold);

  bool get _atEnd =>
      _snapshot.initialized &&
      _snapshot.duration > Duration.zero &&
      _snapshot.position >= _snapshot.duration;

  /// What to show: the live snapshot, or the last healthy one while the
  /// engine is in error or reloading (its own values are zeros then).
  EngineSnapshot get _shown {
    final good = _lastGood;
    if (good == null || (_snapshot.initialized && !_snapshot.hasError)) {
      return _snapshot;
    }
    // No buffer is known while the engine is down: show the held position.
    return good.copyWith(bufferedEnd: good.position, isBuffering: false);
  }

  Duration _clamp(Duration target) {
    final duration = _shown.duration;
    if (target < Duration.zero) return Duration.zero;
    if (target > duration) return duration;
    return target;
  }

  void _refresh() {
    _state = _derive();
    notifyListeners();
  }

  PlayerState _derive() {
    final shown = _shown;
    return PlayerState(
      status: _status(),
      position: shown.position,
      duration: shown.duration,
      bufferedEnd: shown.bufferedEnd,
      networkOnline: _networkUp,
      wantPlaying: _wantPlaying,
      reconnectAttempt: _recovering ? _attempt : 0,
      errorMessage: _failed ? _failureMessage : _snapshot.errorMessage,
    );
  }

  PlayerStatus _status() {
    if (_failed) return PlayerStatus.failed;
    if (!_loadStarted) return PlayerStatus.idle;
    if (_recovering && _wantPlaying) return PlayerStatus.reconnecting;
    if (!_snapshot.initialized) return PlayerStatus.loading;
    if (_stopped) {
      return _networkUp ? PlayerStatus.stopped : PlayerStatus.offline;
    }
    if (!_wantPlaying) {
      return _networkUp ? PlayerStatus.paused : PlayerStatus.offline;
    }
    return _snapshot.isBuffering
        ? PlayerStatus.buffering
        : PlayerStatus.playing;
  }

  @override
  void dispose() {
    if (_disposed) return;
    _disposed = true;
    _attemptTimer?.cancel();
    _timeoutTimer?.cancel();
    unawaited(_engineSub.cancel());
    unawaited(_networkSub.cancel());
    _monitor.dispose();
    unawaited(_engine.dispose());
    super.dispose();
  }
}
