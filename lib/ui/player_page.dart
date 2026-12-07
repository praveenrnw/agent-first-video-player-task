import 'package:flutter/material.dart';

import '../player/controller/player_controller.dart';
import '../player/state/player_state.dart';
import '../player/state/player_status.dart';
import 'seek_bar.dart';
import 'status_badge.dart';
import 'transport_controls.dart';

/// The whole player screen, driven only by [PlayerController.state].
class PlayerPage extends StatelessWidget {
  const PlayerPage({super.key, required this.controller});

  final PlayerController controller;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Resilient video player')),
      body: ListenableBuilder(
        listenable: controller,
        builder: (context, _) {
          final state = controller.state;
          return Column(
            children: [
              Expanded(
                child: ColoredBox(
                  color: Colors.black,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      Center(child: controller.buildView()),
                      if (state.status == PlayerStatus.reconnecting)
                        _ReconnectingOverlay(state: state),
                    ],
                  ),
                ),
              ),
              _Panel(controller: controller, state: state),
            ],
          );
        },
      ),
    );
  }
}

class _ReconnectingOverlay extends StatelessWidget {
  const _ReconnectingOverlay({required this.state});

  final PlayerState state;

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      key: const Key('reconnecting-overlay'),
      color: Colors.black54,
      child: Center(
        child: Semantics(
          liveRegion: true,
          label: 'Reconnecting',
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const CircularProgressIndicator(),
              const SizedBox(height: 12),
              Text(
                'Reconnecting... (attempt ${state.reconnectAttempt})',
                style: const TextStyle(color: Colors.white, fontSize: 18),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Panel extends StatelessWidget {
  const _Panel({required this.controller, required this.state});

  final PlayerController controller;
  final PlayerState state;

  @override
  Widget build(BuildContext context) {
    final ahead = state.bufferedAhead.inSeconds;
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 8,
            alignment: WrapAlignment.center,
            children: [
              StatusBadge(status: state.status),
              NetworkChip(online: state.networkOnline),
              Text(
                'Buffered ahead: ${ahead}s',
                key: const Key('buffered-ahead'),
              ),
            ],
          ),
          SeekBar(state: state, onSeek: controller.seekTo),
          TransportControls(
            state: state,
            onPlay: controller.play,
            onPause: controller.pause,
            onStop: controller.stop,
            onBack: () => controller.seekBy(-PlayerController.seekStep),
            onForward: () => controller.seekBy(PlayerController.seekStep),
          ),
          if (state.status == PlayerStatus.failed) ...[
            Text(
              state.errorMessage ?? 'Playback failed',
              key: const Key('error-text'),
            ),
            const SizedBox(height: 8),
            FilledButton(
              key: const Key('retry'),
              onPressed: controller.retry,
              child: const Text('Retry'),
            ),
          ],
        ],
      ),
    );
  }
}
