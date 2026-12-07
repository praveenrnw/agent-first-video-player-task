import 'package:claude_video_player/network/http_probe.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  final url = Uri.parse('https://example.test/video.mp4');

  test('HEAD 200 is reachable and sends one request', () async {
    final seen = <String>[];
    final probe = HttpProbe(
      url,
      client: MockClient((r) async {
        seen.add(r.method);
        return http.Response('', 200);
      }),
    );
    expect(await probe.check(), isTrue);
    expect(seen, ['HEAD']);
  });

  test('falls back to Range 0-0 when HEAD is rejected', () async {
    final seen = <String>[];
    String? range;
    final probe = HttpProbe(
      url,
      client: MockClient((r) async {
        seen.add(r.method);
        if (r.method == 'HEAD') return http.Response('', 405);
        range = r.headers['Range'];
        return http.Response('x', 206);
      }),
    );
    expect(await probe.check(), isTrue);
    expect(seen, ['HEAD', 'GET']);
    expect(range, 'bytes=0-0');
  });

  test('falls back when HEAD throws, still reachable via Range', () async {
    final probe = HttpProbe(
      url,
      client: MockClient((r) async {
        if (r.method == 'HEAD') throw http.ClientException('cors');
        return http.Response('x', 206);
      }),
    );
    expect(await probe.check(), isTrue);
  });

  test('both requests failing is unreachable', () async {
    final probe = HttpProbe(
      url,
      client: MockClient((r) async => throw http.ClientException('offline')),
    );
    expect(await probe.check(), isFalse);
  });

  test('a server error on both requests is unreachable', () async {
    final probe = HttpProbe(
      url,
      client: MockClient((r) async => http.Response('', 503)),
    );
    expect(await probe.check(), isFalse);
  });

  test('a hung request times out as unreachable', () async {
    final probe = HttpProbe(
      url,
      timeout: const Duration(milliseconds: 20),
      client: MockClient(
        (r) => Future.delayed(
          const Duration(seconds: 5),
          () => http.Response('', 200),
        ),
      ),
    );
    expect(await probe.check(), isFalse);
  });
}
