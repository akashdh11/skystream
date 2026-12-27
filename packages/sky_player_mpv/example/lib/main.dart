import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:sky_player_mpv/sky_player_mpv.dart';
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';

import 'behind_player.dart';
import 'flutter_window.dart';
import 'player_screen.dart';

Future<void> main() async {
  _ExampleBinding();
  // On Windows and Linux Flutter has registered the engine already, and the
  // player has a window of its own.
  if (Platform.isMacOS) SkyPlayerMpv.registerForDevelopment();
  final window = Platform.isMacOS ? null : await FlutterWindow.follow();
  runApp(ExampleApp(SkyPlayerPlatform.create, window: window));
}

final class _ExampleBinding extends WidgetsFlutterBinding with BehindPlayer {}
