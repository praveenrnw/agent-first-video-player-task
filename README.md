# agent-first-video-player-task

A Flutter web proof of concept: a video player for a static MP4 that keeps playing from its buffer when the
network drops, and recovers on its own when the network returns.

## What it does

- Plays an MP4 with play, pause, stop, ±10 s, a seek bar and a "buffered ahead" readout.
- Keeps playing from the browser's buffer during a drop and shows the network as offline.
- Shows "Reconnecting" when the buffer runs out, then resumes at the same position without a click.
- Gives up after 60 s with a Retry button.
- Stays out of the way when paused or stopped: it shows "Offline" and returns to the earlier state.

## Run it

Needs Flutter (built with 3.47.5) and Chrome. `fvm flutter` works in place of `flutter`.

```bash
flutter pub get
flutter build web --release
python3 -m http.server 8099 -d build/web
```

Open <http://localhost:8099> and press Play.

The default sample video comes from a host that serves about 330 KB/s, below the video's bitrate, so expect
frequent buffering. Point the app at another MP4 with `--dart-define=VIDEO_URL=<url>`. The server must send
CORS headers and answer `HEAD` or `Range` requests.

## Test it

```bash
flutter test
```

The tests cover the network monitor, the reconnect state machine (against a fake engine, network and clock)
and the widgets.

To try a network drop by hand, use [`tools/flaky_proxy.py`](tools/flaky_proxy.py), which serves a video and
cuts every connection on request. The steps and results are in
[`docs/manual-checklist.md`](docs/manual-checklist.md).

## How it works

| Folder | Contents |
|---|---|
| `lib/core` | Video URL and reconnect timings |
| `lib/player/engine` | `PlayerEngine` interface and the `video_player` backend |
| `lib/player/state` | Player status and immutable state |
| `lib/player/controller` | The reconnect state machine |
| `lib/network` | Reachability probe and debounced monitor |
| `lib/ui` | Widgets |

| Setting | Value |
|---|---|
| Probe interval | 2 s |
| Probes needed to confirm a drop or recovery | 2 |
| Retry delays | 1, 2, 4, 8, then 15 s |
| Time before "Failed" | 60 s |
| Buffer left that counts as empty | 2 s |

## Limits

- Only the web engine has been run. The Android, iOS and macOS folders are untested.
- The app does not set or cache a buffer. The browser decides how much it holds.
- Retries are limited by time (60 s), not by count.
- Not yet tested: a slow but working network, starting with no connection (live), and seek lag.

## Handoff

### Built

- A video player with play, pause, stop, 10-second skip back and forward, and a seek bar.
- It shows how many seconds of video are already loaded ("buffered ahead").
- If the network drops, it keeps playing the loaded part. When the network returns, it continues from the same spot.
- If it can't reconnect within 60 seconds, it shows a Retry button.

### Verified

- Play, pause, stop, forward and back work.
- 10-second skip and "buffered ahead" work when the network drops and when there is no network.

### Unfinished

- Unusual cases are not checked, such as how retries behave with video still loaded when the network drops.
- No integration tests (tests that run a whole flow from start to end).

### Unsure or untested

- When the network was switched on and off quickly, I checked only the final result, not what happened during the switching.
- I expected 10 seconds of loaded video and 3 retries. That is not how it works: the browser decides how much to load,
  and retrying stops after 60 seconds.

## Docs

- [Handoff](docs/HANDOFF.md)
- [Plan](docs/plans/resilient-video-player-poc.md)
- [Manual checklist and findings](docs/manual-checklist.md)
- [Blocks and predictions](docs/blocks-and-predictions.md)
