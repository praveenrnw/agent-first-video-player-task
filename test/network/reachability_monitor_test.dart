import 'package:claude_video_player/core/reconnect_config.dart';
import 'package:claude_video_player/network/reachability_monitor.dart';
import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';

import '../fakes/fake_network.dart';

const _tick = Duration(seconds: 2);

void main() {
  late FakeNetwork net;
  late ReachabilityMonitor monitor;
  late List<bool> events;

  /// Builds a started monitor inside the fake clock and records its events.
  void setUpMonitor(FakeAsync async, {ReconnectConfig? config}) {
    net = FakeNetwork();
    monitor = ReachabilityMonitor(
      probe: net,
      config: config ?? const ReconnectConfig(probeInterval: _tick),
    );
    events = [];
    monitor.changes.listen(events.add);
    monitor.start();
  }

  test('stable up emits nothing and stays reachable', () {
    fakeAsync((async) {
      setUpMonitor(async);
      async.elapse(_tick * 10);
      expect(events, isEmpty);
      expect(monitor.isReachable, isTrue);
      expect(net.checks, 10);
      monitor.dispose();
    });
  });

  test('one failed probe is not enough; the second flips to unreachable', () {
    fakeAsync((async) {
      setUpMonitor(async);
      net.up = false;
      async.elapse(_tick);
      expect(events, isEmpty);
      expect(monitor.isReachable, isTrue);
      async.elapse(_tick);
      expect(events, [false]);
      expect(monitor.isReachable, isFalse);
      monitor.dispose();
    });
  });

  test('flapping emits nothing', () {
    fakeAsync((async) {
      setUpMonitor(async);
      net.script.addAll([false, true, false, true, false, true]);
      async.elapse(_tick * 6);
      expect(events, isEmpty);
      expect(monitor.isReachable, isTrue);
      monitor.dispose();
    });
  });

  test('recovers after the debounce count of stable up probes', () {
    fakeAsync((async) {
      setUpMonitor(async);
      net.up = false;
      async.elapse(_tick * 2);
      expect(events, [false]);

      net.up = true;
      async.elapse(_tick);
      expect(events, [false], reason: 'one up probe is not enough');
      async.elapse(_tick);
      expect(events, [false, true]);
      expect(monitor.isReachable, isTrue);
      monitor.dispose();
    });
  });

  test('a flap while down does not recover early', () {
    fakeAsync((async) {
      setUpMonitor(async);
      net.up = false;
      async.elapse(_tick * 2);
      net.script.addAll([true, false, true, false]);
      async.elapse(_tick * 4);
      expect(events, [false]);
      expect(monitor.isReachable, isFalse);
      monitor.dispose();
    });
  });

  test('does not repeat a state it already reported', () {
    fakeAsync((async) {
      setUpMonitor(async);
      net.up = false;
      async.elapse(_tick * 8);
      expect(events, [false]);
      monitor.dispose();
    });
  });

  test('debounceCount 1 flips on the first disagreeing probe', () {
    fakeAsync((async) {
      setUpMonitor(
        async,
        config: const ReconnectConfig(probeInterval: _tick, debounceCount: 1),
      );
      net.up = false;
      async.elapse(_tick);
      expect(events, [false]);
      monitor.dispose();
    });
  });

  test('checkNow returns the raw result and counts toward debounce', () {
    fakeAsync((async) {
      setUpMonitor(async);
      monitor.stop();
      net.up = false;

      bool? first;
      monitor.checkNow().then((v) => first = v);
      async.flushMicrotasks();
      expect(first, isFalse);
      expect(events, isEmpty);

      monitor.checkNow();
      async.flushMicrotasks();
      expect(events, [false]);
      monitor.dispose();
    });
  });

  test('checkNow calls during a running probe share it', () {
    fakeAsync((async) {
      setUpMonitor(async);
      monitor.stop();
      net.latency = const Duration(seconds: 1);

      final a = monitor.checkNow();
      final b = monitor.checkNow();
      expect(identical(a, b), isTrue);
      async.elapse(const Duration(seconds: 1));
      expect(net.checks, 1);

      monitor.checkNow();
      async.elapse(const Duration(seconds: 1));
      expect(net.checks, 2);
      monitor.dispose();
    });
  });

  test('a probe that throws counts as unreachable', () {
    fakeAsync((async) {
      setUpMonitor(async);
      net.throwOnCheck = true;
      async.elapse(_tick * 2);
      expect(events, [false]);
      monitor.dispose();
    });
  });

  test('stop halts probing and start resumes it', () {
    fakeAsync((async) {
      setUpMonitor(async);
      async.elapse(_tick * 2);
      monitor.stop();
      expect(monitor.isRunning, isFalse);
      async.elapse(_tick * 5);
      expect(net.checks, 2);

      monitor.start();
      async.elapse(_tick);
      expect(net.checks, 3);
      monitor.dispose();
    });
  });

  test('dispose closes the stream and ignores a late probe result', () {
    fakeAsync((async) {
      setUpMonitor(async, config: const ReconnectConfig(debounceCount: 1));
      net
        ..up = false
        ..latency = const Duration(seconds: 1);
      var done = false;
      monitor.changes.listen(null, onDone: () => done = true);

      monitor.checkNow();
      monitor.dispose();
      async.elapse(const Duration(seconds: 2));

      expect(done, isTrue);
      expect(events, isEmpty);
    });
  });
}
