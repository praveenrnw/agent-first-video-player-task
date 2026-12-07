import 'package:flutter/material.dart';

import '../player/state/player_state.dart';

/// Back 10 s, play or pause, stop, forward 10 s. Every target is 48 dp.
class TransportControls extends StatelessWidget {
  const TransportControls({
    super.key,
    required this.state,
    required this.onPlay,
    required this.onPause,
    required this.onStop,
    required this.onBack,
    required this.onForward,
  });

  final PlayerState state;
  final VoidCallback onPlay;
  final VoidCallback onPause;
  final VoidCallback onStop;
  final VoidCallback onBack;
  final VoidCallback onForward;

  @override
  Widget build(BuildContext context) {
    final canSeek = state.duration > Duration.zero;
    final playing = state.wantPlaying;
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        _Button(
          key: const Key('back-10'),
          icon: Icons.replay_10,
          label: 'Back 10 seconds',
          onPressed: canSeek ? onBack : null,
        ),
        _Button(
          key: const Key('play-pause'),
          icon: playing ? Icons.pause : Icons.play_arrow,
          label: playing ? 'Pause' : 'Play',
          onPressed: playing ? onPause : onPlay,
        ),
        _Button(
          key: const Key('stop'),
          icon: Icons.stop,
          label: 'Stop',
          onPressed: canSeek ? onStop : null,
        ),
        _Button(
          key: const Key('forward-10'),
          icon: Icons.forward_10,
          label: 'Forward 10 seconds',
          onPressed: canSeek ? onForward : null,
        ),
      ],
    );
  }
}

class _Button extends StatelessWidget {
  const _Button({
    super.key,
    required this.icon,
    required this.label,
    required this.onPressed,
  });

  final IconData icon;
  final String label;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    return IconButton(
      icon: Icon(icon),
      iconSize: 32,
      tooltip: label,
      constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
      onPressed: onPressed,
    );
  }
}
