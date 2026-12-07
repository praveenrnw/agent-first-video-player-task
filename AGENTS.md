# claude-video-player

Project rules for Claude Code and opencode (Claude Code reads this through `CLAUDE.md`).
Workflow, model routing and language standards come from the global kit; this file holds only what is true
for this project.

## Stack
flutter, web

## Commands
- Check everything: `wf check`
- Run on web: `fvm flutter build web --release`, then `python3 -m http.server 8099 -d build/web` and open
  http://localhost:8099. Do not use port 5000 (macOS AirPlay answers 403). The debug dev server (`flutter run -d web-server`)
  stalled to a blank page in the Claude browser pane; use the release build there.
- One test file: `fvm flutter test test/<path>_test.dart`

## Layout
- `lib/core` config and shared constants; `lib/player/engine` PlayerEngine interface + video_player backend;
  `lib/player/state` status enum and immutable state; `lib/player/controller` the state machine (ChangeNotifier);
  `lib/network` reachability probe and monitor; `lib/ui` widgets. Platform code only behind the engine/probe interfaces.
- `test/fakes` FakeEngine and FakeNetwork shared by controller tests.

## Conventions
- Plain ChangeNotifier, no Riverpod. User intent (wantPlaying) is separate from displayed status.
- Reachability is decided by probe (HEAD, then Range 0-0), never by connectivity flags alone.
- The sample URL lives only in `lib/core/config.dart`.

## Docs
Delivery docs live in `docs/`; start with `docs/STATE.md`.
