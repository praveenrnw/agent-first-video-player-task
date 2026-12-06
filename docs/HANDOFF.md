# Handoff

updated: 2026-12-07 · branch: master (user chose to stay on it; no commits yet)

## Goal and done check
Flutter web POC: video from a static MP4 keeps playing or auto-recovers when the network drops.
Done = unit tests (reconnect state machine, fakes) + widget tests green, `wf check` clean, manual Chrome checklist in
`docs/manual-checklist.md`. Full brief is summarised in `docs/plans/resilient-video-player-poc.md`.

## Where we are
Step 3 of 8. T1 (spike) and T2 (core model) are DONE. `wf check` passes (format, analyze, test).
T2 added: `lib/player/state/player_status.dart` (enum), `lib/player/state/player_state.dart` (immutable `PlayerState`,
`copyWith(clearError:)`, `bufferedAhead` clamped to zero), `lib/core/reconnect_config.dart` (const `ReconnectConfig`:
`probeInterval` 2 s, `debounceCount` 2, `backoff` 1/2/4/8/15 s, `reconnectTimeout` 60 s, `lowBufferThreshold` 2 s;
`backoffFor(attempt)` is 1-based, below 1 -> first delay, past the end -> last delay), and
`test/player/state/player_state_test.dart`. Nothing committed.

## Next step
T3 in `docs/plans/resilient-video-player-poc.md`: `lib/network/network_probe.dart`, `http_probe.dart`,
`reachability_monitor.dart`, `test/fakes/fake_network.dart`, `test/network/reachability_monitor_test.dart`
(debounced `Stream<bool>` plus `checkNow()`; use `config.debounceCount` and `config.probeInterval`).
Then T4 controller happy path, T5 reconnect, T6 UI, T7 widget tests, T8 checklist.

## Read first
- `docs/plans/resilient-video-player-poc.md` (tasks + design decisions)
- `lib/core/reconnect_config.dart` and `lib/player/engine/player_engine.dart` (the interfaces everything else is built on)
- `AGENTS.md`

## Decisions (also in STATE.md)
- Sample URL is `bbb_sunflower_1080p_30fps_normal.mp4` on distribution.bbb3d.renderfarming.net (276 MB, 634 s, https,
  CORS `*`, HEAD 200, Range 206). The Google `gtv-videos-bucket` sample now returns 403; archive.org redirects to nodes with no CORS.
- Probe verified from a web page: `fetch` HEAD -> 200, `Range: bytes=0-0` -> 206 (Content-Range header not exposed; not needed).
- `offline` badge = network down while not playing; playing with buffer left stays `playing` with a separate network chip.
- No connectivity_plus in the POC (probe only).
- Engine `load()` never throws; failures arrive as a snapshot with `errorMessage`. Load timeout 20 s.

## Gotchas
- Port 5000 is macOS AirPlay (403). Use 8099.
- `flutter run -d web-server` (debug/DDC) rendered a blank page in the Claude browser pane; use `flutter build web --release`
  plus `python3 -m http.server 8099 -d build/web`.
- Play needs a user click (autoplay policy); the pane click works.

## Questions for the user
None open.
