import 'package:claude_video_player/core/reconnect_config.dart';
import 'package:claude_video_player/player/state/player_state.dart';
import 'package:claude_video_player/player/state/player_status.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('PlayerState.bufferedAhead', () {
    test('is bufferedEnd minus position', () {
      const state = PlayerState(
        position: Duration(seconds: 10),
        bufferedEnd: Duration(seconds: 25),
      );
      expect(state.bufferedAhead, const Duration(seconds: 15));
    });

    test('keeps fractional seconds', () {
      const state = PlayerState(
        position: Duration(milliseconds: 1200),
        bufferedEnd: Duration(milliseconds: 3700),
      );
      expect(state.bufferedAhead, const Duration(milliseconds: 2500));
    });

    test('is zero when bufferedEnd equals position', () {
      const state = PlayerState(
        position: Duration(seconds: 7),
        bufferedEnd: Duration(seconds: 7),
      );
      expect(state.bufferedAhead, Duration.zero);
    });

    test('is clamped to zero when bufferedEnd is behind position', () {
      const state = PlayerState(
        position: Duration(seconds: 9),
        bufferedEnd: Duration(seconds: 4),
      );
      expect(state.bufferedAhead, Duration.zero);
    });
  });

  group('PlayerState.copyWith', () {
    const base = PlayerState(
      status: PlayerStatus.playing,
      position: Duration(seconds: 5),
      duration: Duration(seconds: 600),
      bufferedEnd: Duration(seconds: 30),
      networkOnline: false,
      wantPlaying: true,
      reconnectAttempt: 2,
      errorMessage: 'boom',
    );

    test('keeps every field when nothing is passed', () {
      final copy = base.copyWith();
      expect(copy.status, PlayerStatus.playing);
      expect(copy.position, const Duration(seconds: 5));
      expect(copy.duration, const Duration(seconds: 600));
      expect(copy.bufferedEnd, const Duration(seconds: 30));
      expect(copy.networkOnline, isFalse);
      expect(copy.wantPlaying, isTrue);
      expect(copy.reconnectAttempt, 2);
      expect(copy.errorMessage, 'boom');
    });

    test('changes only the fields passed', () {
      final copy = base.copyWith(
        status: PlayerStatus.reconnecting,
        networkOnline: true,
        reconnectAttempt: 3,
      );
      expect(copy.status, PlayerStatus.reconnecting);
      expect(copy.networkOnline, isTrue);
      expect(copy.reconnectAttempt, 3);
      expect(copy.position, const Duration(seconds: 5));
      expect(copy.wantPlaying, isTrue);
      expect(copy.errorMessage, 'boom');
    });

    test('clearError removes the error message', () {
      expect(base.copyWith(clearError: true).errorMessage, isNull);
    });

    test('starts idle, online and with no intent', () {
      const initial = PlayerState();
      expect(initial.status, PlayerStatus.idle);
      expect(initial.networkOnline, isTrue);
      expect(initial.wantPlaying, isFalse);
      expect(initial.reconnectAttempt, 0);
      expect(initial.errorMessage, isNull);
    });
  });

  group('ReconnectConfig', () {
    test('has sensible defaults for the real app', () {
      const config = ReconnectConfig();
      expect(config.probeInterval, const Duration(seconds: 2));
      expect(config.debounceCount, 2);
      expect(config.reconnectTimeout, const Duration(seconds: 60));
      expect(config.lowBufferThreshold, const Duration(seconds: 2));
      expect(config.backoff, isNotEmpty);
    });

    test('backoffFor walks the schedule and repeats the last delay', () {
      const config = ReconnectConfig(
        backoff: [
          Duration(milliseconds: 10),
          Duration(milliseconds: 20),
          Duration(milliseconds: 40),
        ],
      );
      expect(config.backoffFor(1), const Duration(milliseconds: 10));
      expect(config.backoffFor(2), const Duration(milliseconds: 20));
      expect(config.backoffFor(3), const Duration(milliseconds: 40));
      expect(config.backoffFor(4), const Duration(milliseconds: 40));
      expect(config.backoffFor(50), const Duration(milliseconds: 40));
    });

    test('backoffFor uses the first delay for attempts below 1', () {
      const config = ReconnectConfig(
        backoff: [Duration(milliseconds: 5), Duration(milliseconds: 9)],
      );
      expect(config.backoffFor(0), const Duration(milliseconds: 5));
      expect(config.backoffFor(-3), const Duration(milliseconds: 5));
    });

    test('tests can shrink every value', () {
      const config = ReconnectConfig(
        probeInterval: Duration(milliseconds: 10),
        debounceCount: 1,
        backoff: [Duration(milliseconds: 5)],
        reconnectTimeout: Duration(milliseconds: 100),
        lowBufferThreshold: Duration(milliseconds: 50),
      );
      expect(config.probeInterval, const Duration(milliseconds: 10));
      expect(config.debounceCount, 1);
      expect(config.backoffFor(7), const Duration(milliseconds: 5));
    });
  });
}
