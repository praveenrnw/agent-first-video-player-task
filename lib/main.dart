import 'package:flutter/material.dart';

import 'core/config.dart';
import 'network/http_probe.dart';
import 'network/reachability_monitor.dart';
import 'player/controller/player_controller.dart';
import 'player/engine/video_player_engine.dart';
import 'ui/player_page.dart';

void main() => runApp(const PlayerApp());

class PlayerApp extends StatefulWidget {
  const PlayerApp({super.key});

  @override
  State<PlayerApp> createState() => _PlayerAppState();
}

class _PlayerAppState extends State<PlayerApp> {
  late final PlayerController _controller;

  @override
  void initState() {
    super.initState();
    final url = Uri.parse(kVideoUrl);
    _controller = PlayerController(
      engine: VideoPlayerEngine(),
      url: url,
      monitor: ReachabilityMonitor(probe: HttpProbe(url)),
    );
    _controller.load();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Resilient video player',
      theme: ThemeData(colorSchemeSeed: Colors.indigo, useMaterial3: true),
      home: PlayerPage(controller: _controller),
    );
  }
}
