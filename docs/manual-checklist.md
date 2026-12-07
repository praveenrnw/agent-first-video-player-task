# Manual checklist: network drop in Chrome

Run against the real `<video>` element and the real reachability probe. The browser pane has no offline switch,
so `tools/flaky_proxy.py` stands in for the network: it streams the sample video and can cut every connection.

## Setup

The sample host serves only about 330 KB/s, below the video's 435 KB/s bitrate, so it never builds a buffer.
Use a short local clip for the drop cases (generated, nothing downloaded):

```bash
ffmpeg -f lavfi -i testsrc2=size=640x360:rate=30 -f lavfi -i sine -t 240 -c:v libx264 -b:v 1000k \
  -pix_fmt yuv420p -g 30 -c:a aac -movflags +faststart /tmp/clip.mp4
python3 tools/flaky_proxy.py --port 8100 --kbps 400 --file /tmp/clip.mp4      # terminal 1
fvm flutter build web --release --dart-define='VIDEO_URL=http://localhost:8100/video.mp4?v=1'
python3 -m http.server 8099 -d build/web                                       # terminal 2, open http://localhost:8099
```

Change `?v=1` whenever the clip changes: the browser caches by URL (the proxy sends `no-store`, but older
cache entries survive). Cut and restore the network with `curl localhost:8100/ctl/down` and `curl localhost:8100/ctl/up`.
In real Chrome the DevTools Network "Offline" toggle does the same job.

Timings (defaults): probe every 2 s, a drop or recovery is confirmed after 2 probes (about 4 s), retries
after 1, 2, 4, 8, 15 s, `Failed` after 60 s of reconnecting. The throttle (400 KB/s against a 133 KB/s clip)
lets the buffer grow about 2 s per second, so 20 s after Play there are roughly 20-30 s ahead.

## Cases

Result: PASS / FAIL / NOTE. "Badge" is the status pill, "chip" is the network chip.

| # | Case | Steps | Expected | Result |
|---|------|-------|----------|--------|
| 1 | Plays | Press Play, wait 10 s | Badge Playing, position advances, buffered-ahead grows | PASS: Playing at 0:20, buffered ahead 23 s |
| 2 | Drop, buffer left | Play 30 s, `down`, wait 8 s | Chip Network offline within about 5 s; badge stays Playing; position keeps advancing | PASS: chip offline about 8 s after the cut, badge stays Playing, position advances |
| 3 | Buffer runs out | Keep it down until the buffer is used up | Badge Reconnecting, overlay shows attempt number | PASS: Reconnecting overlay with attempt number when the buffer ran out (about 1:06) |
| 4 | Auto-resume | `up` | Overlay clears and playback continues from the same position without a click | PASS: after `up` resumed within about 8 s at the stall position, no click |
| 5 | Never recovers | Drop until stalled, stay down 70 s | Badge Failed, error text, Retry button | PASS: Failed after about 60 s, error text and Retry shown, position held |
| 6 | Retry | `up`, press Retry | Reconnecting, then Playing from the same position | PASS: `up` then Retry: Playing again from the held position in under 8 s |
| 7 | Drop while paused | Pause, `down`, wait 6 s | Badge Offline, chip offline; `up` returns it to Paused | PASS: Offline badge; `up` returns to Paused; buffered-ahead kept growing while paused (32 s to 34 s) |
| 8 | Drop while stopped | Stop, `down`, wait 6 s | Badge Offline; `up` returns it to Stopped | PASS: Offline badge, position 0:00; `up` returns to Stopped |
| 9 | Drop during seek | Playing, `down`, press +10 repeatedly past the buffer | Reconnecting at the new position; `up` resumes there | PASS: 5 x +10 past the buffer while down gave Reconnecting at 1:05; `up` resumed at 1:05 |
| 10 | Flapping | Alternate `down` and `up` every 1 s for 15 s | No status thrash: badge does not flip to Reconnecting | PASS (end state): 8 down/up cycles at 1 s left Playing, network online; sampled at the end, not during |
| 11 | Controls | Back 10, forward 10, stop, play after stop | Position moves 10 s, clamps at 0, Stop returns to 0:00 | PASS: back 10 clamps at 0:00, +10 moves, Stop returns to 0:00 |

## Run log

2026-12-07, Chrome in the Claude browser pane, release build, local clip through `tools/flaky_proxy.py`. All 11 cases pass.

### Findings
- F1 (not a bug): the real sample host serves about 330 KB/s, below the video bitrate, so on that source the
  player legitimately shows Buffering most of the time. Drop tests need a local clip.
- F2 (fixed): on web, `video_player` refreshes `value.buffered` only when `position` is read, and its timer runs
  only while playing, so the buffered range was stale while paused (the UI said 2 s, the element had 22 s) and
  playing with the network already down could briefly read as out of buffer. Fix: `VideoPlayerEngine` polls
  `controller.position` every 500 ms. Verified live: buffered-ahead grows while paused.
- F3 (fixed): when the engine errored on a dead connection the UI showed 0:00 / 0:00 and a bogus buffered-ahead
  (the errored element's values). Fix: `PlayerController` keeps the last healthy position, duration and buffer
  while the engine is in error or reloading, and seeks during that time set the reload position. Unit test added.
- F4 (setup): Chrome replayed cached bytes of an earlier clip served under the same URL, which looked like
  endless decode errors. The recovery loop kept retrying, as designed. Use a new `?v=` per clip.
- Observation: a buffer-exhausting drop surfaces as a media error (`PIPELINE_ERROR_READ: data source error`),
  not as a plain stall, so recovery normally goes through reload at the last position, not `play()`.
- Not covered: DevTools Offline toggle in the user's own Chrome, and a long (10 min) soak.
