import 'package:claude_video_player/network/network_probe.dart';

/// Scriptable [NetworkProbe] for tests.
///
/// Answers from [script] first (one entry per check), then from [up].
class FakeNetwork implements NetworkProbe {
  FakeNetwork({this.up = true, this.latency = Duration.zero});

  /// Answer once the script is used up.
  bool up;

  /// Time each check takes. Use with `fake_async` to hold a probe in flight.
  Duration latency;

  /// Answers to hand out before falling back to [up].
  final List<bool> script = [];

  /// How many checks have started.
  int checks = 0;

  /// Makes the next checks throw, to test the monitor's safety net.
  bool throwOnCheck = false;

  @override
  Future<bool> check() async {
    checks++;
    if (throwOnCheck) throw StateError('probe blew up');
    final answer = script.isNotEmpty ? script.removeAt(0) : up;
    if (latency > Duration.zero) await Future<void>.delayed(latency);
    return answer;
  }
}
