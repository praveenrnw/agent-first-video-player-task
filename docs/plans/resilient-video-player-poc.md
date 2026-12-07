# Plan: resilient video player poc

date: 2026-12-07 · status: approved (brief pasted by user 2026-12-07) · spec: the brief (see docs/HANDOFF.md) · ADRs: none yet

## Approach
Build the riskiest thing first (real MP4 on Flutter web through our own `PlayerEngine`), then the pure-Dart core
(state model, network probe, controller state machine) against fakes, then UI, then widget tests and the manual
Chrome checklist. Everything platform-specific hides behind `PlayerEngine` and `NetworkProbe`, so the reconnect
logic is unit-testable and Android/iOS/desktop only need new engine/probe implementations.

Design decisions (also in docs/STATE.md):
- State: plain `ChangeNotifier` (`PlayerController`); no Riverpod, the POC has one controller.
- User intent (`wantPlaying`) is kept apart from displayed status. Auto-resume plays only if intent was play.
- Status `offline` = probe says unreachable while NOT playing (paused, stopped, idle): nothing is stalled, we only
  note the link is down. While playing with buffer left the badge stays `playing` and a separate network chip shows.
  `reconnecting` = playback needs data (buffer exhausted, or engine errored) and the network is down or retrying.
- Reachability = probe (HEAD, falling back to GET `Range: bytes=0-0`) with debounce (N consecutive results to flip).
  `connectivity_plus` is not used in the POC; the interface leaves a slot for a hint.
- Recovery: if the engine is healthy, just `play()` again when data flows. If engine is in error state, `load()` the
  source again with `startAt` = last known position, restore play/pause intent.
- Timeout: after `reconnectTimeout` of continuous failure the status becomes `failed`; Retry restarts the cycle.

## Tasks
Rule for every task: `wf check` passes before it is marked done, and evidence (command output or screenshot
described in text) is shown before the next task starts.

### T1: Spike - sample MP4 plays on Flutter web through PlayerEngine   [x] done 2026-12-07
- Files: pubspec.yaml, lib/core/config.dart, lib/player/engine/player_engine.dart,
  lib/player/engine/video_player_engine.dart, lib/main.dart (throwaway page)
- Do: add `video_player`; define `PlayerEngine` (load, play, pause, seekTo, snapshot stream, buildView, dispose);
  implement with `VideoPlayerController.networkUrl`; one config constant for the URL; temporary page with
  play/pause and position text.
- Done when: `wf check` passes, `flutter build web` succeeds, and in Chrome the video renders and position advances
  after Play (checked in the browser pane).

### T2: Core model - status, state, config, clamping   [x] done 2026-12-07
- Files: lib/core/reconnect_config.dart, lib/player/state/player_status.dart, lib/player/state/player_state.dart,
  test/player/state/player_state_test.dart
- Do: `PlayerStatus` enum (idle, loading, playing, paused, stopped, buffering, reconnecting, offline, failed);
  immutable `PlayerState` (+ copyWith, `bufferedAhead`); `ReconnectConfig` (probe interval, debounce count,
  backoff schedule, timeout, low-buffer threshold) as a const class so tests can shrink it.
- Done when: `wf check` passes; unit test covers `bufferedAhead` and copyWith.

### T3: Network layer - NetworkProbe, HttpProbe, ReachabilityMonitor, FakeNetwork   [x] done 2026-12-07
- Files: lib/network/network_probe.dart, lib/network/http_probe.dart, lib/network/reachability_monitor.dart,
  test/fakes/fake_network.dart, test/network/reachability_monitor_test.dart
- Do: debounced `Stream<bool>` plus `Future<bool> checkNow()`; flapping must not emit a transition until N
  consecutive agreeing probes. Use `fake_async` style time control.
- Done when: `wf check` passes; tests: debounce, flapping emits nothing, recover after stable up.

### T4: PlayerController - happy path   [x] done 2026-12-07
- Files: lib/player/controller/player_controller.dart, test/fakes/fake_engine.dart, test/player/controller_happy_test.dart
- Do: load, play, pause, stop (seek 0 + pause, status `stopped`), seekBy(+/-10s) clamped to [0, duration], seekTo,
  mirroring engine snapshots into `PlayerState`.
- Done when: `wf check` passes; tests: play, pause, stop, +10, -10, clamp at 0, clamp at duration.

### T5: PlayerController - reconnect state machine   [x] done 2026-12-07
- Files: lib/player/controller/player_controller.dart (change), test/player/controller_reconnect_test.dart
- Do: implement drop handling, backoff, timeout, retry, engine-error reload and seek-back, intent preservation.
- Tests (each a named case): drop while playing with buffer left keeps playing; buffer exhausted -> reconnecting ->
  auto-resume at same position; drop while paused -> stays paused; drop while stopped -> stays stopped;
  drop during seek; drop during buffering; flapping network no thrash; never recovers -> failed, Retry works;
  engine error state -> reload and seek back; restore paused intent after reload.
- Done when: `wf check` passes and all cases above are green.

### T6: UI - controls, badge, seek bar, readouts, Retry   [x] done 2026-12-07
- Files: lib/ui/player_page.dart, lib/ui/status_badge.dart, lib/ui/transport_controls.dart,
  lib/ui/seek_bar.dart, lib/main.dart (real app wiring)
- Do: widgets driven by `PlayerState`; Retry button only when `failed`; "Reconnecting..." overlay; buffered-ahead
  seconds text; semantic labels, 48dp targets.
- Done when: `wf check` passes; app runs in Chrome with all controls working.

### T7: Widget tests   [x] done 2026-12-07
- Files: test/ui/*.dart
- Do: badge text/colour per status, controls enabled/disabled per status, Retry visible only in failed,
  seek bar shows position/duration, buffered readout.
- Done when: `wf check` passes, all nine statuses covered.

### T8: Manual Chrome checklist and docs   [x] done 2026-12-07
- Files: docs/manual-checklist.md, docs/STATE.md, docs/HANDOFF.md, AGENTS.md
- Do: DevTools Network (Slow 3G, then Offline and back) steps for playing / paused / stopped / seeking / buffering;
  expected badge and behaviour per row. Run what can be run in the browser pane and record results.
- Done when: checklist written, STATE and HANDOFF updated, `wf check` passes.

## Risks and rollback
- CORS: HEAD/Range probe from the web page needs the video host to send CORS headers. Verified during T1; if the
  sample host blocks it, switch the sample URL or probe via a different mechanism (decision goes in an ADR).
- `video_player_web` hides the browser's buffered ranges? It exposes `value.buffered`; confirm real values in T1.
- DevTools "Offline" blocks new requests but may keep an in-flight media stream alive; the checklist notes this.

## Verification
End to end: `fvm flutter test`, `wf check`, `fvm flutter build web`, then the manual checklist in Chrome.
