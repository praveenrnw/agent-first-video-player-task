import 'package:flutter/material.dart';

import '../player/state/player_status.dart';

/// Short label shown for each [PlayerStatus].
String statusLabel(PlayerStatus status) => switch (status) {
  PlayerStatus.idle => 'Idle',
  PlayerStatus.loading => 'Loading',
  PlayerStatus.playing => 'Playing',
  PlayerStatus.paused => 'Paused',
  PlayerStatus.stopped => 'Stopped',
  PlayerStatus.buffering => 'Buffering',
  PlayerStatus.reconnecting => 'Reconnecting',
  PlayerStatus.offline => 'Offline',
  PlayerStatus.failed => 'Failed',
};

Color _statusColor(PlayerStatus status) => switch (status) {
  PlayerStatus.playing => Colors.green.shade700,
  PlayerStatus.buffering ||
  PlayerStatus.loading ||
  PlayerStatus.reconnecting => Colors.orange.shade800,
  PlayerStatus.offline || PlayerStatus.failed => Colors.red.shade700,
  _ => Colors.blueGrey.shade600,
};

/// The displayed player status as a coloured pill.
class StatusBadge extends StatelessWidget {
  const StatusBadge({super.key, required this.status});

  final PlayerStatus status;

  @override
  Widget build(BuildContext context) {
    final label = statusLabel(status);
    return Semantics(
      label: 'Player status: $label',
      excludeSemantics: true,
      child: _Pill(
        key: const Key('status-badge'),
        color: _statusColor(status),
        text: label,
      ),
    );
  }
}

/// Separate chip for the debounced network state.
class NetworkChip extends StatelessWidget {
  const NetworkChip({super.key, required this.online});

  final bool online;

  @override
  Widget build(BuildContext context) {
    final label = online ? 'Network online' : 'Network offline';
    return Semantics(
      label: label,
      excludeSemantics: true,
      child: _Pill(
        key: const Key('network-chip'),
        color: online ? Colors.green.shade700 : Colors.red.shade700,
        text: label,
        icon: online ? Icons.wifi : Icons.wifi_off,
      ),
    );
  }
}

class _Pill extends StatelessWidget {
  const _Pill({super.key, required this.color, required this.text, this.icon});

  final Color color;
  final String text;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (icon != null) ...[
              Icon(icon, size: 16, color: Colors.white),
              const SizedBox(width: 6),
            ],
            Text(
              text,
              style: const TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
