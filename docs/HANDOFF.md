# Handoff

updated: 2026-12-07 · branch: master (nothing committed since T2)

## Goal and done check
Flutter web POC: video from a static MP4 keeps playing or auto-recovers when the network drops.
Done = unit + widget tests green, `wf check` clean, manual Chrome checklist run. ALL MET (build phase complete).

## Where we are
T1-T8 DONE. `wf check` passes; 86 tests. Manual checklist `docs/manual-checklist.md`: 11/11 PASS (run live in the
browser pane with `tools/flaky_proxy.py` cutting the connection; findings F1-F4 recorded there).
Two real-engine bugs were found by the live run and fixed: (F2) `VideoPlayerEngine` polls `controller.position` every
500 ms because `video_player_web` only refreshes buffered ranges on position reads; (F3) `PlayerController` holds the last
healthy position/duration/buffer while the engine is in error or reloading (`_lastGood`, `_shown`).
Also added: `kVideoUrl` (`--dart-define=VIDEO_URL=...`) in `lib/core/config.dart`; `tools/flaky_proxy.py`.
Decision (user confirmed): drop while paused/stopped shows `offline`.

## Next step
1. `wf-review` on the full diff (everything is uncommitted: lib/, test/, tools/, docs/, platform folders).
2. Commit on master (user chose to stay on it); `.gitignore` already exists. Do not commit `build/`.
3. Not covered by the run: DevTools Offline toggle in the user's own Chrome (real sample URL, slow host), a 10 min soak,
   Android/iOS/desktop engines (only the web engine exists; platform code sits behind `PlayerEngine`/`NetworkProbe`).
Known nits: `HttpProbe` client not closed on dispose; the flaky proxy prints a traceback when the browser resets a connection.

## Read first
- `docs/manual-checklist.md` (results and findings), `lib/player/controller/player_controller.dart` (class doc),
  `lib/player/engine/video_player_engine.dart`, `AGENTS.md`

## Decisions (also in STATE.md)
- Sample URL on distribution.bbb3d.renderfarming.net (Google bucket 403; the host serves ~330 KB/s, below the bitrate).
- No connectivity_plus (probe only). Monitor starts optimistic (reachable). Engine `load()` never throws; load timeout 20 s.

## Gotchas
- Port 5000 is macOS AirPlay; use 8099. Debug `flutter run -d web-server` blanks in the pane; use the release build.
- Browser caches the video by URL: change `?v=` when the test clip changes.
- Flutter canvas: page text is empty in the pane; verify with screenshots or the `<video>` element via JS.

## Questions for the user
None open.
