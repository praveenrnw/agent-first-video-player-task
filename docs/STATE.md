# Project state

phase: build (plan approved; T2 of 8 done)
updated: 2026-12-07

## Artifacts
- plan: plans/resilient-video-player-poc.md — draft
- plan: docs/plans/resilient-video-player-poc.md (approved 2026-12-07; brief supplied by user)
- handoff: docs/HANDOFF.md (live state)

## Next action
T3: network layer (NetworkProbe, HttpProbe, ReachabilityMonitor, FakeNetwork; see plan). Start from docs/HANDOFF.md.

## Open questions
<!-- questions waiting on the user; remove when answered and record the answer in the right doc -->

## Log
- 2026-12-07 project initialised
- 2026-12-07 T1 spike done: sample MP4 plays on Flutter web via PlayerEngine; buffered ranges and CORS HEAD/Range probes verified in browser
- 2026-12-07 decision: ChangeNotifier controller, probe-only reachability, `offline` = down while not playing; sample URL moved to renderfarming.net host (Google bucket 403)
- 2026-12-07 T2 done: PlayerStatus, immutable PlayerState (bufferedAhead clamped), const ReconnectConfig in lib/core/reconnect_config.dart (backoffFor is 1-based, last delay repeats); unit test added; `wf check` passes
