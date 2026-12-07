/// The single sample video used by the POC.
///
/// Big Buck Bunny, 1080p, about 10 minutes and 276 MB. It is long on purpose:
/// a short clip buffers fully and hides a network drop. The host answers
/// `HEAD` and `Range` requests and sends `Access-Control-Allow-Origin: *`, which
/// the web reachability probe needs.
const String kSampleVideoUrl =
    'https://distribution.bbb3d.renderfarming.net/video/mp4/'
    'bbb_sunflower_1080p_30fps_normal.mp4';

/// The URL the app plays: the sample, unless `--dart-define=VIDEO_URL=...` is given.
///
/// The manual checklist points it at `tools/flaky_proxy.py` so a network drop
/// can be simulated.
const String kVideoUrl = String.fromEnvironment(
  'VIDEO_URL',
  defaultValue: kSampleVideoUrl,
);
