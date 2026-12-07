/// Asks "can this device reach the video host right now?".
///
/// Implementations must never throw: any failure means unreachable.
abstract interface class NetworkProbe {
  /// Runs one reachability check and returns true if the host answered.
  Future<bool> check();
}
