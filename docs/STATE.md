# Project state

phase: review (T1-T8 done; build complete)
updated: 2026-12-07

## Artifacts
- plan: plans/resilient-video-player-poc.md — draft
- plan: docs/plans/resilient-video-player-poc.md (approved 2026-12-07; brief supplied by user)
- handoff: docs/HANDOFF.md (live state)
- review notes: docs/blocks-and-predictions.md (blocks, invariant, predictions, numbers)

## Next action
Run wf-review on the whole POC diff, then commit (nothing committed since T2). Start from docs/HANDOFF.md.

## Open questions
<!-- questions waiting on the user; remove when answered and record the answer in the right doc -->

## Log
- 2026-12-07 project initialised
- 2026-12-07 T1 spike done: sample MP4 plays on Flutter web via PlayerEngine; buffered ranges and CORS HEAD/Range probes verified in browser
- 2026-12-07 decision: ChangeNotifier controller, probe-only reachability, `offline` = down while not playing; sample URL moved to renderfarming.net host (Google bucket 403)
- 2026-12-07 T2 done: PlayerStatus, immutable PlayerState (bufferedAhead clamped), const ReconnectConfig in lib/core/reconnect_config.dart (backoffFor is 1-based, last delay repeats); unit test added; `wf check` passes
- 2026-12-07 T3 done: NetworkProbe, HttpProbe (HEAD then Range 0-0, 3 s timeout each), ReachabilityMonitor (starts reachable, flips after debounceCount agreeing probes, checkNow shares an in-flight probe), FakeNetwork; monitor and probe tests added; `wf check` passes
- 2026-12-07 T4 done: PlayerController (ChangeNotifier) happy path with FakeEngine; status derived from engine snapshot + user intent (wantPlaying, stopped); seek clamped to [0, duration]; end of media drops play intent; `wf check` passes
- 2026-12-07 T5 done: reconnect state machine in PlayerController (recovery loop with backoff, immediate retry on confirmed network return, reload at last position on engine error, timeout -> failed, retry()). Decision: drop while paused/stopped shows `offline` (wantPlaying false, no recovery, back to paused/stopped on return). 18 reconnect tests; `wf check` passes
- 2026-12-07 decision confirmed by user: `offline` badge when the network is down while paused or stopped
- 2026-12-07 T6 done: lib/ui (player_page, status_badge, seek_bar, transport_controls), lib/main.dart wired to VideoPlayerEngine + HttpProbe + PlayerController; checked in browser pane (play, +10 -> buffering, stop -> 0:00 stopped, no console errors); network-drop behaviour not yet exercised live (T8)
- 2026-12-07 T7 done: test/ui/player_page_test.dart (12 widget tests + formatDuration unit tests) over FakeEngine/FakeNetwork; removed placeholder test/widget_test.dart; 85 tests total; `wf check` passes
- 2026-12-07 T8 done: docs/manual-checklist.md run live in the browser pane via tools/flaky_proxy.py; all 11 cases pass. Found and fixed two real-engine issues: stale buffered range while paused (engine polls position) and zeroed position/duration while the engine is in error (controller holds last healthy values). `wf check` passes
