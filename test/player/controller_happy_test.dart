import 'dart:async';

import 'package:claude_video_player/network/reachability_monitor.dart';
import 'package:claude_video_player/player/controller/player_controller.dart';
import 'package:claude_video_player/player/state/player_status.dart';
import 'package:flutter_test/flutter_test.dart';

import '../fakes/fake_engine.dart';
import '../fakes/fake_network.dart';

Duration s(int seconds) => Duration(seconds: seconds);

void main() {
  late FakeEngine engine;
  late PlayerController controller;

  setUp(() {
    engine = FakeEngine(duration: s(100));
    controller = PlayerController(
      engine: engine,
      url: Uri.parse('https://x.test/v.mp4'),
      monitor: ReachabilityMonitor(probe: FakeNetwork()),
    );
  });

  tearDown(() => controller.dispose());

  Future<void> loaded() => controller.load();

  test(
    'starts idle, then loading, then paused once the media is ready',
    () async {
      expect(controller.state.status, PlayerStatus.idle);

      engine.loadGate = Completer();
      final loading = controller.load();
      expect(controller.state.status, PlayerStatus.loading);

      engine.loadGate!.complete();
      await loading;
      expect(controller.state.status, PlayerStatus.paused);
      expect(controller.state.duration, s(100));
      expect(controller.state.wantPlaying, isFalse);
    },
  );

  test('load is only run once', () async {
    await loaded();
    await controller.load();
    expect(engine.calls.where((c) => c.startsWith('load')), hasLength(1));
  });

  test('a failed load is not shown as ready and keeps the message', () async {
    engine.loadError = 'no luck';
    await loaded();
    expect(controller.state.status, PlayerStatus.loading);
    expect(controller.state.errorMessage, 'no luck');
    expect(controller.state.reconnectAttempt, 1);
  });

  test('play starts playback and shows playing', () async {
    await loaded();
    await controller.play();
    expect(engine.calls.last, 'play');
    expect(controller.state.status, PlayerStatus.playing);
    expect(controller.state.wantPlaying, isTrue);
  });

  test('play before the media is ready starts as soon as it loads', () async {
    engine.loadGate = Completer();
    final loading = controller.load();
    await controller.play();
    expect(engine.calls, ['load 0']);
    expect(controller.state.status, PlayerStatus.loading);

    engine.loadGate!.complete();
    await loading;
    expect(engine.calls, ['load 0', 'play']);
    expect(controller.state.status, PlayerStatus.playing);
  });

  test('pause stops playback and shows paused', () async {
    await loaded();
    await controller.play();
    await controller.pause();
    expect(engine.calls.last, 'pause');
    expect(controller.state.status, PlayerStatus.paused);
    expect(controller.state.wantPlaying, isFalse);
  });

  test('stop pauses, returns to 0 and shows stopped', () async {
    await loaded();
    await controller.play();
    engine.change(position: s(42));
    await controller.stop();

    expect(engine.calls.sublist(engine.calls.length - 2), ['pause', 'seek 0']);
    expect(controller.state.status, PlayerStatus.stopped);
    expect(controller.state.position, Duration.zero);
    expect(controller.state.wantPlaying, isFalse);
  });

  test('play after stop plays from the start', () async {
    await loaded();
    await controller.play();
    await controller.stop();
    await controller.play();
    expect(controller.state.status, PlayerStatus.playing);
    expect(controller.state.position, Duration.zero);
  });

  test('seekBy +10 moves forward 10 seconds', () async {
    await loaded();
    engine.change(position: s(30));
    await controller.seekBy(PlayerController.seekStep);
    expect(engine.calls.last, 'seek 40');
    expect(controller.state.position, s(40));
  });

  test('seekBy -10 moves back 10 seconds', () async {
    await loaded();
    engine.change(position: s(30));
    await controller.seekBy(-PlayerController.seekStep);
    expect(engine.calls.last, 'seek 20');
    expect(controller.state.position, s(20));
  });

  test('seekBy clamps at 0', () async {
    await loaded();
    engine.change(position: s(4));
    await controller.seekBy(-PlayerController.seekStep);
    expect(engine.calls.last, 'seek 0');
    expect(controller.state.position, Duration.zero);
  });

  test('seekBy clamps at the duration', () async {
    await loaded();
    engine.change(position: s(95));
    await controller.seekBy(PlayerController.seekStep);
    expect(engine.calls.last, 'seek 100');
    expect(controller.state.position, s(100));
  });

  test('seekTo clamps both ends', () async {
    await loaded();
    await controller.seekTo(s(500));
    expect(engine.calls.last, 'seek 100');
    await controller.seekTo(-s(5));
    expect(engine.calls.last, 'seek 0');
  });

  test('seeking before the media is ready does nothing', () async {
    await controller.seekBy(PlayerController.seekStep);
    expect(engine.calls, isEmpty);
  });

  test('seeking while stopped leaves stopped and shows paused', () async {
    await loaded();
    await controller.stop();
    await controller.seekBy(PlayerController.seekStep);
    expect(controller.state.status, PlayerStatus.paused);
    expect(controller.state.position, s(10));
  });

  test('snapshots are mirrored into the state', () async {
    await loaded();
    await controller.play();
    engine.change(position: s(12), bufferedEnd: s(20));
    expect(controller.state.position, s(12));
    expect(controller.state.bufferedAhead, s(8));
  });

  test('engine buffering while wanting to play shows buffering', () async {
    await loaded();
    await controller.play();
    engine.change(isBuffering: true);
    expect(controller.state.status, PlayerStatus.buffering);
    engine.change(isBuffering: false);
    expect(controller.state.status, PlayerStatus.playing);
  });

  test('buffering while paused stays paused', () async {
    await loaded();
    engine.change(isBuffering: true);
    expect(controller.state.status, PlayerStatus.paused);
  });

  test('reaching the end drops the play intent and shows paused', () async {
    await loaded();
    await controller.play();
    engine.change(position: s(100), isPlaying: false);
    expect(controller.state.status, PlayerStatus.paused);
    expect(controller.state.wantPlaying, isFalse);
  });

  test('play at the end restarts from 0', () async {
    await loaded();
    engine.change(position: s(100));
    await controller.play();
    expect(engine.calls.sublist(engine.calls.length - 2), ['seek 0', 'play']);
  });

  test('listeners are notified on changes', () async {
    var count = 0;
    controller.addListener(() => count++);
    await loaded();
    final afterLoad = count;
    expect(afterLoad, greaterThan(0));
    await controller.play();
    expect(count, greaterThan(afterLoad));
  });

  test('dispose disposes the engine and ignores later calls', () async {
    await loaded();
    controller.dispose();
    await controller.play();
    expect(engine.calls.last, 'dispose');
  });
}
