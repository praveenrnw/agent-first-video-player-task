import 'package:flutter/material.dart';

import '../player/state/player_state.dart';

/// `m:ss`, or `h:mm:ss` from one hour up.
String formatDuration(Duration d) {
  final total = d.inSeconds < 0 ? 0 : d.inSeconds;
  final h = total ~/ 3600;
  final m = (total % 3600) ~/ 60;
  final sec = (total % 60).toString().padLeft(2, '0');
  return h > 0 ? '$h:${m.toString().padLeft(2, '0')}:$sec' : '$m:$sec';
}

/// Position slider with the buffered range shown as the secondary track.
class SeekBar extends StatefulWidget {
  const SeekBar({super.key, required this.state, required this.onSeek});

  final PlayerState state;
  final ValueChanged<Duration> onSeek;

  @override
  State<SeekBar> createState() => _SeekBarState();
}

class _SeekBarState extends State<SeekBar> {
  /// Slider value while the user drags, in milliseconds.
  double? _dragging;

  @override
  Widget build(BuildContext context) {
    final state = widget.state;
    final total = state.duration.inMilliseconds.toDouble();
    final enabled = total > 0;
    final max = enabled ? total : 1.0;
    final position = (_dragging ?? state.position.inMilliseconds.toDouble())
        .clamp(0.0, max);
    final buffered = state.bufferedEnd.inMilliseconds.toDouble().clamp(
      0.0,
      max,
    );
    final shown = Duration(milliseconds: position.round());

    return Row(
      children: [
        Text(formatDuration(shown), key: const Key('position-text')),
        Expanded(
          child: Semantics(
            label: 'Seek bar',
            value:
                '${formatDuration(shown)} of '
                '${formatDuration(state.duration)}',
            child: Slider(
              key: const Key('seek-bar'),
              value: position,
              secondaryTrackValue: buffered,
              max: max,
              onChanged: enabled ? (v) => setState(() => _dragging = v) : null,
              onChangeEnd: (v) {
                setState(() => _dragging = null);
                widget.onSeek(Duration(milliseconds: v.round()));
              },
            ),
          ),
        ),
        Text(formatDuration(state.duration), key: const Key('duration-text')),
      ],
    );
  }
}
