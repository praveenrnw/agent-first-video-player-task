import 'package:claude_video_player/core/reconnect_config.dart';
import 'package:claude_video_player/network/reachability_monitor.dart';
import 'package:claude_video_player/player/controller/player_controller.dart';
import 'package:claude_video_player/player/state/player_state.dart';
import 'package:claude_video_player/player/state/player_status.dart';
import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:claude_video_player/player/engine/player_engine.dart';

import '../fakes/fake_engine.dart';
import '../fakes/fake_network.dart';

Duration s(int seconds) => Duration(seconds: seconds);

/// Debounce is 2 probes every 2 s, so a drop or recovery is confirmed in 4 s.
const _confirm = Duration(seconds: 4);

/// One controller wired to fakes, running inside a fake clock.
class Rig {
  Rig(this.async) {
    controller = PlayerController(
      engine: engine,
      url: Uri.parse('https://x.test/v.mp4'),
      monitor: ReachabilityMonitor(probe: net, config: config),
      config: config,
    );
  }

  final FakeAsync async;
  final engine = FakeEngine(duration: s(100));
  final net = FakeNetwork();
  final config = const ReconnectConfig();
  late final PlayerController controller;

  PlayerState get state => controller.state;
  PlayerStatus get status => controller.state.status;
  int get loads => engine.calls.where((c) => c.startsWith('load')).length;

  /// Loads, plays and moves to [position] with 30 s of buffer ahead.
  void startPlaying({int position = 10}) {
    controller.load();
    async.flushMicrotasks();
    controller.play();
    async.flushMicrotasks();
    engine.change(position: s(position), bufferedEnd: s(position + 30));
  }

  /// Loads and moves to [position], paused.
  void startPaused({int position = 10}) {
    controller.load();
    async.flushMicrotasks();
    engine.change(position: s(position), bufferedEnd: s(position + 30));
  }

  /// The buffer is used up and the engine waits for data.
  void exhaustBuffer() {
    engine.change(bufferedEnd: engine.snapshot.position, isBuffering: true);
  }

  /// Data flows again with 30 s ahead.
  void dataFlows() {
    final p = engine.snapshot.position;
    engine.change(bufferedEnd: p + s(30), isBuffering: false);
  }

  void dropNetwork() {
    net.up = false;
    async.elapse(_confirm);
  }

  void restoreNetwork() {
    net.up = true;
    async.elapse(_confirm);
  }

  void elapse(Duration d) => async.elapse(d);
}

void withRig(String name, void Function(Rig r) body) {
  test(name, () {
    fakeAsync((async) {
      final rig = Rig(async);
      body(rig);
      rig.controller.dispose();
    });
  });
}

void main() {
  withRig('drop while playing with buffer left keeps playing', (r) {
    r.startPlaying();
    final callsBefore = List.of(r.engine.calls);

    r.dropNetwork();
    expect(r.status, PlayerStatus.playing);
    expect(r.state.networkOnline, isFalse);
    expect(r.state.reconnectAttempt, 0);

    r.restoreNetwork();
    expect(r.status, PlayerStatus.playing);
    expect(r.state.networkOnline, isTrue);
    expect(r.engine.calls, callsBefore, reason: 'no engine call was needed');
  });

  withRig('buffer exhausted -> reconnecting -> auto-resume at same position', (
    r,
  ) {
    r.startPlaying(position: 50);
    r.dropNetwork();
    r.exhaustBuffer();
    expect(r.status, PlayerStatus.reconnecting);
    expect(r.state.reconnectAttempt, greaterThan(0));
    expect(r.state.wantPlaying, isTrue);

    r.restoreNetwork();
    expect(r.engine.calls.last, 'play', reason: 'resumed without reload');
    r.dataFlows();

    expect(r.status, PlayerStatus.playing);
    expect(r.state.position, s(50));
    expect(r.state.reconnectAttempt, 0);
    expect(r.loads, 1);
    expect(r.engine.calls.where((c) => c.startsWith('seek')), isEmpty);
  });

  withRig('drop while paused -> stays paused', (r) {
    r.startPaused(position: 30);
    final callsBefore = List.of(r.engine.calls);

    r.dropNetwork();
    expect(r.status, PlayerStatus.offline, reason: 'paused and unreachable');
    expect(r.state.wantPlaying, isFalse);
    expect(r.state.reconnectAttempt, 0);
    expect(r.state.position, s(30));

    r.restoreNetwork();
    expect(r.status, PlayerStatus.paused);
    expect(r.engine.calls, callsBefore);
  });

  withRig('drop while stopped -> stays stopped', (r) {
    r.startPlaying();
    r.controller.stop();
    r.async.flushMicrotasks();
    expect(r.status, PlayerStatus.stopped);
    final callsBefore = List.of(r.engine.calls);

    r.dropNetwork();
    expect(r.status, PlayerStatus.offline, reason: 'stopped and unreachable');
    expect(r.state.position, Duration.zero);
    expect(r.state.reconnectAttempt, 0);

    r.restoreNetwork();
    expect(r.status, PlayerStatus.stopped);
    expect(r.engine.calls, callsBefore);
  });

  withRig('drop during seek', (r) {
    r.startPlaying(position: 10);
    r.dropNetwork();
    expect(r.status, PlayerStatus.playing);

    // Seek past the buffer: the new spot has nothing buffered.
    r.controller.seekTo(s(70));
    r.async.flushMicrotasks();
    r.exhaustBuffer();
    expect(r.status, PlayerStatus.reconnecting);
    expect(r.state.position, s(70));

    r.restoreNetwork();
    r.dataFlows();
    expect(r.status, PlayerStatus.playing);
    expect(r.state.position, s(70));
    expect(r.loads, 1);
  });

  withRig('drop during buffering', (r) {
    r.startPlaying(position: 20);
    r.exhaustBuffer();
    expect(r.status, PlayerStatus.buffering, reason: 'network still up');

    r.dropNetwork();
    expect(r.status, PlayerStatus.reconnecting);

    r.restoreNetwork();
    r.dataFlows();
    expect(r.status, PlayerStatus.playing);
    expect(r.state.position, s(20));
  });

  withRig('flapping network no thrash', (r) {
    r.startPlaying(position: 20);
    r.exhaustBuffer();
    final callsBefore = List.of(r.engine.calls);

    // Probes alternate, so the debounced state never changes.
    r.net.script.addAll([false, true, false, true, false, true, false, true]);
    r.elapse(s(16));

    expect(r.state.networkOnline, isTrue);
    expect(r.status, PlayerStatus.buffering, reason: 'never reconnecting');
    expect(r.state.reconnectAttempt, 0);
    expect(r.engine.calls, callsBefore);
  });

  withRig('flapping while reconnecting does not reload', (r) {
    r.startPlaying(position: 20);
    r.dropNetwork();
    r.exhaustBuffer();
    expect(r.status, PlayerStatus.reconnecting);

    r.net.script.addAll([true, false, true, false, true, false]);
    r.elapse(s(12));

    expect(r.loads, 1, reason: 'a healthy engine is never reloaded');
    expect(r.status, PlayerStatus.reconnecting);
  });

  withRig('never recovers -> failed, Retry works', (r) {
    r.startPlaying(position: 20);
    r.dropNetwork();
    r.exhaustBuffer();
    expect(r.status, PlayerStatus.reconnecting);

    r.elapse(r.config.reconnectTimeout + s(1));
    expect(r.status, PlayerStatus.failed);
    expect(r.state.errorMessage, isNotNull);
    expect(r.state.reconnectAttempt, 0);

    final callsAtFail = List.of(r.engine.calls);
    r.elapse(s(30));
    expect(r.engine.calls, callsAtFail, reason: 'gave up: no more attempts');

    r.net.up = true;
    r.controller.retry();
    r.async.flushMicrotasks();
    expect(r.status, PlayerStatus.reconnecting);
    expect(r.engine.calls.last, 'play');

    r.dataFlows();
    expect(r.status, PlayerStatus.playing);
    expect(r.state.errorMessage, isNull);
    expect(r.state.position, s(20));
  });

  withRig('retry while still offline goes round again', (r) {
    r.startPlaying(position: 20);
    r.dropNetwork();
    r.exhaustBuffer();
    r.elapse(r.config.reconnectTimeout + s(1));
    expect(r.status, PlayerStatus.failed);

    r.controller.retry();
    r.async.flushMicrotasks();
    expect(r.status, PlayerStatus.reconnecting);
    r.elapse(r.config.reconnectTimeout + s(1));
    expect(r.status, PlayerStatus.failed);
  });

  withRig('engine error state -> reload and seek back', (r) {
    r.startPlaying(position: 70);
    r.engine.change(errorMessage: 'decode failed', isPlaying: false);
    expect(r.status, PlayerStatus.reconnecting);
    expect(r.state.errorMessage, 'decode failed');

    r.elapse(s(2)); // first backoff delay is 1 s
    expect(r.engine.calls, containsAllInOrder(['load 70', 'play']));
    expect(r.status, PlayerStatus.playing);
    expect(r.state.position, s(70));
    expect(r.state.reconnectAttempt, 0);
    expect(r.state.errorMessage, isNull);
  });

  withRig('position and duration are held while the engine is in error', (r) {
    r.startPlaying(position: 70);
    // A real engine reports zeros once it errors.
    r.engine.emit(const EngineSnapshot(errorMessage: 'network error'));
    expect(r.status, PlayerStatus.reconnecting);
    expect(r.state.position, s(70));
    expect(r.state.duration, s(100));
    expect(r.state.bufferedAhead, Duration.zero);

    r.controller.seekBy(PlayerController.seekStep);
    r.async.flushMicrotasks();
    r.elapse(s(2));
    expect(
      r.engine.calls,
      contains('load 80'),
      reason: 'reload at the new spot',
    );
    expect(r.state.position, s(80));
  });

  withRig('engine error while offline reloads once the network is back', (r) {
    r.startPlaying(position: 70);
    r.dropNetwork();
    r.engine.change(errorMessage: 'network error', isPlaying: false);
    r.elapse(s(10));
    expect(r.loads, 1, reason: 'host unreachable: do not reload yet');
    expect(r.status, PlayerStatus.reconnecting);

    r.restoreNetwork();
    expect(r.engine.calls, containsAllInOrder(['load 70', 'play']));
    expect(r.status, PlayerStatus.playing);
    expect(r.state.position, s(70));
  });

  withRig('restore paused intent after reload', (r) {
    r.startPaused(position: 70);
    r.engine.change(errorMessage: 'boom');
    expect(r.status, PlayerStatus.paused, reason: 'nothing to show yet');

    r.elapse(s(2));
    expect(r.engine.calls.last, 'load 70', reason: 'reloaded, not played');
    expect(r.status, PlayerStatus.paused);
    expect(r.state.wantPlaying, isFalse);
    expect(r.state.position, s(70));
    expect(r.state.reconnectAttempt, 0);
  });

  withRig('retries follow the backoff schedule', (r) {
    r.startPlaying(position: 20);
    r.dropNetwork();
    r.exhaustBuffer();

    final seen = <int>[];
    r.controller.addListener(() {
      final n = r.state.reconnectAttempt;
      if (seen.isEmpty || seen.last != n) seen.add(n);
    });
    r.elapse(s(40));
    expect(seen, containsAllInOrder([2, 3, 4]));
  });

  withRig('pausing during recovery ends it', (r) {
    r.startPlaying(position: 20);
    r.dropNetwork();
    r.exhaustBuffer();
    expect(r.status, PlayerStatus.reconnecting);

    r.controller.pause();
    r.async.flushMicrotasks();
    expect(r.status, PlayerStatus.offline);
    expect(r.state.reconnectAttempt, 0);

    final callsBefore = List.of(r.engine.calls);
    r.elapse(r.config.reconnectTimeout + s(5));
    expect(r.status, PlayerStatus.offline, reason: 'no timeout after pause');
    expect(r.engine.calls, callsBefore);
  });

  withRig('play with an empty buffer while offline goes straight to '
      'reconnecting', (r) {
    r.startPaused(position: 20);
    r.engine.change(bufferedEnd: s(20));
    r.dropNetwork();
    expect(r.status, PlayerStatus.offline);

    r.controller.play();
    r.async.flushMicrotasks();
    expect(r.status, PlayerStatus.reconnecting);

    r.restoreNetwork();
    r.dataFlows();
    expect(r.status, PlayerStatus.playing);
  });

  withRig('failed load recovers when the source comes back', (r) {
    r.engine.loadError = 'no luck';
    r.controller.load();
    r.async.flushMicrotasks();
    expect(r.status, PlayerStatus.loading);

    r.engine.loadError = null;
    r.elapse(s(2));
    expect(r.engine.calls.last, 'load 0');
    expect(r.status, PlayerStatus.paused);
    expect(r.state.errorMessage, isNull);
  });

  withRig('failed load that never recovers ends as failed', (r) {
    r.engine.loadError = 'no luck';
    r.controller.load();
    r.async.flushMicrotasks();
    r.elapse(r.config.reconnectTimeout + s(1));
    expect(r.status, PlayerStatus.failed);
    expect(r.state.errorMessage, 'no luck');
  });
}
