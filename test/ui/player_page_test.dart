import 'package:claude_video_player/network/reachability_monitor.dart';
import 'package:claude_video_player/player/controller/player_controller.dart';
import 'package:claude_video_player/ui/player_page.dart';
import 'package:claude_video_player/ui/seek_bar.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../fakes/fake_engine.dart';
import '../fakes/fake_network.dart';

Duration s(int seconds) => Duration(seconds: seconds);

/// A controller wired to fakes, shown in a [PlayerPage].
class UiRig {
  UiRig(this.tester) {
    controller = PlayerController(
      engine: engine,
      url: Uri.parse('https://x.test/v.mp4'),
      monitor: ReachabilityMonitor(probe: net),
    );
  }

  final WidgetTester tester;
  final engine = FakeEngine(duration: s(100));
  final net = FakeNetwork();
  late final PlayerController controller;

  Future<void> show() async {
    await tester.pumpWidget(
      MaterialApp(home: PlayerPage(controller: controller)),
    );
  }

  /// Loads, plays and moves to [position] with 30 s of buffer ahead.
  Future<void> startPlaying({int position = 10}) async {
    await controller.load();
    await controller.play();
    engine.change(position: s(position), bufferedEnd: s(position + 30));
    await tester.pump();
  }

  /// Takes the network down and waits until the drop is confirmed.
  Future<void> dropNetwork() async {
    net.up = false;
    await tester.pump(s(2));
    await tester.pump(s(2));
    await tester.pump();
  }

  void exhaustBuffer() {
    engine.change(bufferedEnd: engine.snapshot.position, isBuffering: true);
  }

  String get badge => _textIn('status-badge');
  String get chip => _textIn('network-chip');
  String get position => _textIn('position-text');

  String _textIn(String key) {
    final finder = find.byKey(Key(key));
    final text = find.descendant(of: finder, matching: find.byType(Text));
    if (text.evaluate().isNotEmpty) return tester.widget<Text>(text).data!;
    return tester.widget<Text>(finder).data!;
  }

  Future<void> tapKey(String key) async {
    await tester.tap(find.byKey(Key(key)));
    await tester.pump();
  }

  bool enabled(String key) {
    final button = find.descendant(
      of: find.byKey(Key(key)),
      matching: find.byType(IconButton),
    );
    return tester.widget<IconButton>(button).onPressed != null;
  }
}

void uiTest(String name, Future<void> Function(UiRig r) body) {
  testWidgets(name, (tester) async {
    final rig = UiRig(tester);
    try {
      await rig.show();
      await body(rig);
    } finally {
      // Stops the monitor's timer so the test can end cleanly.
      rig.controller.dispose();
      await tester.pumpWidget(const SizedBox());
    }
  });
}

void main() {
  group('formatDuration', () {
    test('formats minutes and seconds', () {
      expect(formatDuration(Duration.zero), '0:00');
      expect(formatDuration(s(65)), '1:05');
      expect(formatDuration(s(634)), '10:34');
    });

    test('adds hours from one hour up', () {
      expect(formatDuration(s(3600)), '1:00:00');
      expect(formatDuration(s(3725)), '1:02:05');
    });

    test('a negative duration shows as zero', () {
      expect(formatDuration(-s(5)), '0:00');
    });
  });

  uiTest('before loading: idle, online, seek buttons disabled', (r) async {
    expect(r.badge, 'Idle');
    expect(r.chip, 'Network online');
    expect(r.enabled('back-10'), isFalse);
    expect(r.enabled('forward-10'), isFalse);
    expect(r.enabled('stop'), isFalse);
    expect(r.enabled('play-pause'), isTrue);
    expect(find.byKey(const Key('retry')), findsNothing);
    expect(find.byKey(const Key('reconnecting-overlay')), findsNothing);
  });

  uiTest('after loading: paused with the duration shown', (r) async {
    await r.controller.load();
    await r.tester.pump();
    expect(r.badge, 'Paused');
    expect(r.position, '0:00');
    expect(find.text('1:40'), findsOneWidget);
    expect(r.enabled('back-10'), isTrue);
    expect(r.enabled('stop'), isTrue);
  });

  uiTest('play/pause button toggles and changes its label', (r) async {
    await r.controller.load();
    await r.tester.pump();
    expect(find.byTooltip('Play'), findsOneWidget);

    await r.tapKey('play-pause');
    expect(r.badge, 'Playing');
    expect(find.byTooltip('Pause'), findsOneWidget);
    expect(r.engine.calls.last, 'play');

    await r.tapKey('play-pause');
    expect(r.badge, 'Paused');
    expect(find.byTooltip('Play'), findsOneWidget);
    expect(r.engine.calls.last, 'pause');
  });

  uiTest('stop returns to 0:00 and shows Stopped', (r) async {
    await r.startPlaying(position: 42);
    expect(r.position, '0:42');
    await r.tapKey('stop');
    expect(r.badge, 'Stopped');
    expect(r.position, '0:00');
  });

  uiTest('forward and back move by 10 seconds', (r) async {
    await r.startPlaying(position: 30);
    await r.tapKey('forward-10');
    expect(r.position, '0:40');
    await r.tapKey('back-10');
    await r.tapKey('back-10');
    expect(r.position, '0:20');
  });

  uiTest('tapping the seek bar seeks', (r) async {
    await r.startPlaying(position: 10);
    await r.tester.tap(find.byKey(const Key('seek-bar')));
    await r.tester.pump();
    expect(r.engine.calls.last, startsWith('seek '));
    final seconds = int.parse(r.engine.calls.last.split(' ').last);
    expect(seconds, inInclusiveRange(40, 60), reason: 'middle of 100 s');
  });

  uiTest('shows buffered-ahead seconds', (r) async {
    await r.startPlaying(position: 10);
    r.engine.change(bufferedEnd: s(25));
    await r.tester.pump();
    expect(find.text('Buffered ahead: 15s'), findsOneWidget);
  });

  uiTest('network drop with buffer left: chip offline, badge still Playing', (
    r,
  ) async {
    await r.startPlaying();
    await r.dropNetwork();
    expect(r.chip, 'Network offline');
    expect(r.badge, 'Playing');
    expect(find.byKey(const Key('reconnecting-overlay')), findsNothing);
  });

  uiTest('network drop while paused shows Offline', (r) async {
    await r.controller.load();
    await r.tester.pump();
    await r.dropNetwork();
    expect(r.badge, 'Offline');
    expect(r.chip, 'Network offline');
  });

  uiTest('overlay appears only while reconnecting', (r) async {
    await r.startPlaying();
    expect(find.byKey(const Key('reconnecting-overlay')), findsNothing);

    await r.dropNetwork();
    r.exhaustBuffer();
    await r.tester.pump();
    expect(r.badge, 'Reconnecting');
    expect(find.byKey(const Key('reconnecting-overlay')), findsOneWidget);
    expect(find.textContaining('Reconnecting...'), findsOneWidget);
    expect(find.byKey(const Key('retry')), findsNothing);

    r.net.up = true;
    await r.tester.pump(s(4));
    r.engine.change(
      bufferedEnd: r.engine.snapshot.position + s(30),
      isBuffering: false,
    );
    await r.tester.pump();
    expect(r.badge, 'Playing');
    expect(find.byKey(const Key('reconnecting-overlay')), findsNothing);
  });

  uiTest('Retry shows only when failed and starts recovery again', (r) async {
    await r.startPlaying();
    await r.dropNetwork();
    r.exhaustBuffer();
    await r.tester.pump(s(65));

    expect(r.badge, 'Failed');
    expect(find.byKey(const Key('retry')), findsOneWidget);
    expect(find.byKey(const Key('error-text')), findsOneWidget);
    expect(find.byKey(const Key('reconnecting-overlay')), findsNothing);

    await r.tapKey('retry');
    expect(r.badge, 'Reconnecting');
    expect(find.byKey(const Key('retry')), findsNothing);
    expect(find.byKey(const Key('reconnecting-overlay')), findsOneWidget);
  });

  uiTest('touch targets are at least 48 dp and have labels', (r) async {
    await r.controller.load();
    await r.tester.pump();
    for (final key in ['back-10', 'play-pause', 'stop', 'forward-10']) {
      final size = r.tester.getSize(find.byKey(Key(key)));
      expect(size.width, greaterThanOrEqualTo(48), reason: key);
      expect(size.height, greaterThanOrEqualTo(48), reason: key);
    }
    expect(find.byTooltip('Back 10 seconds'), findsOneWidget);
    expect(find.byTooltip('Forward 10 seconds'), findsOneWidget);
    expect(find.byTooltip('Stop'), findsOneWidget);
    expect(find.bySemanticsLabel('Player status: Paused'), findsOneWidget);
  });
}
