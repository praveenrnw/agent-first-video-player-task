# Handoff: video player

## Built

- A video player with play, pause, stop, 10-second skip back and forward, and a seek bar.
- It shows how many seconds of video are already loaded ("buffered ahead").
- If the network drops, it keeps playing the loaded part. When the network returns, it continues from the same spot.
- If it can't reconnect within 60 seconds, it shows a Retry button.

## Verified

- Play, pause, stop, forward and back work.
- 10-second skip and "buffered ahead" work when the network drops and when there is no network.

## Unfinished

- Unusual cases are not checked, such as how retries behave with video still loaded when the network drops.
- No integration tests (tests that run a whole flow from start to end).

## Unsure or untested

- When the network was switched on and off quickly, I checked only the final result, not what happened during the switching.
- I expected 10 seconds of loaded video and 3 retries. That is not how it works: the browser decides how much to load,
  and retrying stops after 60 seconds.
