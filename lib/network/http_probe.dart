import 'package:http/http.dart' as http;

import 'network_probe.dart';

/// Reachability probe over HTTP.
///
/// Sends `HEAD` first. If that fails or is rejected, it sends a `GET` with
/// `Range: bytes=0-0`, which servers that refuse `HEAD` usually still answer
/// with a one-byte 206. Any 2xx answer counts as reachable.
class HttpProbe implements NetworkProbe {
  HttpProbe(
    this.url, {
    http.Client? client,
    this.timeout = const Duration(seconds: 3),
  }) : _client = client ?? http.Client();

  final Uri url;

  /// Limit for each of the two requests.
  final Duration timeout;

  final http.Client _client;

  @override
  Future<bool> check() async {
    if (await _attempt(() => _client.head(url))) return true;
    return _attempt(
      () => _client.get(url, headers: const {'Range': 'bytes=0-0'}),
    );
  }

  Future<bool> _attempt(Future<http.Response> Function() send) async {
    try {
      final response = await send().timeout(timeout);
      return response.statusCode >= 200 && response.statusCode < 300;
    } catch (_) {
      // Offline, DNS failure, CORS rejection, timeout: all mean unreachable.
      return false;
    }
  }

  /// Closes the underlying client.
  void dispose() => _client.close();
}
